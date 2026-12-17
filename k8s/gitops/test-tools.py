#!/usr/bin/env python3
"""Offline installer regression tests with real archives and SHA256 verification."""
import hashlib
import io
import os
import shutil
from pathlib import Path
import subprocess
import tarfile
import tempfile
import unittest

SCRIPT = Path(__file__).with_name('tools.sh').resolve()
ARTIFACTS = (
    ('flux_2.8.3_linux_amd64.tar.gz', 'flux-checksums.txt', 'flux'),
    ('helm-v3.19.4-linux-amd64.tar.gz', 'helm-checksums.txt', 'linux-amd64/helm'),
    ('cosign-linux-amd64', 'cosign-checksums.txt', None),
)


class ToolInstallerTests(unittest.TestCase):
    def run_installer(self, target=None, fault=None):
        with tempfile.TemporaryDirectory(prefix='fixly-tools-test-') as directory:
            root = Path(directory)
            fixtures = root / 'fixtures'
            fixtures.mkdir()
            bindir = root / 'bin'
            bindir.mkdir()
            # Explicit PATH containing only required standard utilities: no rg.
            for name in ('bash', 'mkdir', 'mktemp', 'rm', 'awk', 'wc', 'grep',
                         'sha256sum', 'tar', 'gzip', 'install', 'cp'):
                (bindir / name).symlink_to(shutil.which(name))
            executable = b'#!/bin/sh\necho fixture-tool-version\n'
            for artifact, manifest, member in ARTIFACTS:
                archive = fixtures / artifact
                if member:
                    with tarfile.open(archive, 'w:gz') as bundle:
                        info = tarfile.TarInfo(member)
                        info.size = len(executable)
                        info.mode = 0o755
                        bundle.addfile(info, io.BytesIO(executable))
                else:
                    archive.write_bytes(executable)
                digest = hashlib.sha256(archive.read_bytes()).hexdigest()
                entry = f'{digest}  {artifact}\n'
                text = entry if manifest == 'helm-checksums.txt' else f'{"0" * 64}  unrelated-file\n' + entry
                if target == manifest:
                    text = {
                        'empty': '',
                        'missing-file': text,
                        'missing-entry': f'{digest}  prefix-{artifact}\n',
                        'malformed': f'not-a-hash  {artifact}\n',
                        'duplicate': entry + entry,
                        'mismatch': f'{"0" * 64}  {artifact}\n',
                    }[fault]
                if not (target == manifest and fault == 'missing-file'):
                    (fixtures / manifest).write_text(text)
            # Mimic curl's output contract; missing-file simulates a broken fetch.
            curl = bindir / 'curl'
            curl.write_text('''#!/bin/bash
url= output=
while [[ $# -gt 0 ]]; do
  case "$1" in
    https://*) url=$1; shift ;;
    -o) output=$2; shift 2 ;;
    *) shift ;;
  esac
done
case "$url" in
  *flux*checksums.txt) source=flux-checksums.txt ;;
  *helm*.sha256sum) source=helm-checksums.txt ;;
  *cosign_checksums.txt) source=cosign-checksums.txt ;;
  *) source=${url##*/} ;;
esac
if [[ -e "$FIXTURES/$source" ]]; then cp "$FIXTURES/$source" "$output"; fi
''')
            curl.chmod(0o755)
            env = {**os.environ, 'PATH': str(bindir), 'FIXTURES': str(fixtures),
                   'FIXLY_TOOLS_DIR': str(root / 'installed')}
            result = subprocess.run([str(bindir / 'bash'), str(SCRIPT)], env=env,
                                    text=True, capture_output=True)
            installed = {p.name for p in (root / 'installed').iterdir()}
            return result, installed

    def test_valid_install_without_ripgrep(self):
        result, installed = self.run_installer()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(installed, {'flux', 'helm', 'cosign'})
        self.assertEqual(result.stdout.count('fixture-tool-version'), 3)

    def test_invalid_checksums_fail_before_installing_affected_tool(self):
        for _, manifest, member in ARTIFACTS:
            for fault in ('empty', 'missing-file', 'missing-entry', 'malformed',
                          'duplicate', 'mismatch'):
                with self.subTest(manifest=manifest, fault=fault):
                    result, installed = self.run_installer(manifest, fault)
                    self.assertNotEqual(result.returncode, 0)
                    tool = member.split('/')[-1] if member else 'cosign'
                    self.assertNotIn(tool, installed)
                    if fault == 'mismatch':
                        self.assertIn('FAILED', result.stdout)
                    else:
                        self.assertIn('Checksum validation error', result.stderr)
                        self.assertNotIn('no properly formatted', result.stderr)


if __name__ == '__main__':
    unittest.main()
