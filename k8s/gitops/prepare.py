#!/usr/bin/env python3
"""Build a secret-free Helm chart from the existing Kubernetes implementation."""
import argparse,json,os,re,shutil,subprocess,tempfile
from pathlib import Path
import yaml
ROOT=Path(__file__).resolve().parents[2]
HELM=os.environ.get('HELM','helm')
APPS=('backend','frontend','migration')
def values(sha,images,repository):
    if not re.fullmatch('[a-f0-9]{40}',sha): raise ValueError('Full source SHA required')
    repository=repository.lower()
    if not re.fullmatch('[a-z0-9_.-]+/[a-z0-9_.-]+',repository): raise ValueError('owner/repository required')
    for app in APPS:
        if not re.fullmatch(re.escape('ghcr.io/'+repository+'-'+app)+r'@sha256:[a-f0-9]{64}',images.get(app,'')):
            raise ValueError('Expected complete digest-pinned release for '+app)
    return {'release':{'sha':sha},'images':images}
def build(output,version,sha,images,repository):
    data=values(sha,images,repository)
    if not re.fullmatch(r'0\.[1-9][0-9]*\.[1-9][0-9]*',version): raise ValueError('Expected 0.run_number.run_attempt chart version')
    output=Path(output)
    if output.exists(): raise ValueError('Output directory must not already exist')
    shutil.copytree(ROOT/'k8s/gitops/chart',output)
    base=output/'base';base.mkdir()
    for app in ['backend','frontend']:
        shutil.copyfile(ROOT/f'k8s/apps/{app}.yaml',base/f'{app}.yaml')
    shutil.copyfile(ROOT/'k8s/migration.yaml',base/'migration.yaml')
    for service in yaml.safe_load_all((ROOT/'k8s/base/services.yaml').read_text()):
        name=service['metadata']['name']
        if name in ['backend','frontend']:
            (base/f'service-{name}.yaml').write_text(yaml.safe_dump(service,sort_keys=False))
    (output/'nginx.conf').write_bytes(subprocess.check_output(['node',str(ROOT/'k8s/nginx.mjs')]))
    # Keep runtime script at chart root for .Files.Get (not under templates).
    shutil.copyfile(output/'files/verify.mjs',output/'verify.mjs')
    chart=yaml.safe_load((output/'Chart.yaml').read_text())
    chart.update(version=version,appVersion=json.loads((ROOT/'src/Backend/package.json').read_text())['version'])
    chart['annotations']['org.opencontainers.image.source']='https://github.com/'+repository
    (output/'Chart.yaml').write_text(yaml.safe_dump(chart,sort_keys=False))
    (output/'values.yaml').write_text(yaml.safe_dump(data,sort_keys=False))
    subprocess.run([HELM,'lint','--strict',str(output)],check=True)
    rendered=subprocess.check_output([HELM,'template','fixly',str(output),'--namespace','fixly'],text=True)
    objects=list(yaml.safe_load_all(rendered)); validate_render(objects,sha,images)
    return objects

def validate_render(objects,sha,images):
    allowed={'Deployment':{'backend','frontend'},'Service':{'backend','frontend'},'ConfigMap':{'nginx','fixly-release-test'},'Job':{'fixly-migrate-r1','fixly-test-r1'}}
    found=set()
    for obj in objects:
        kind=obj['kind'];name=obj['metadata']['name']
        if kind not in allowed or name not in allowed[kind] or obj['metadata'].get('namespace')!='fixly':
            raise ValueError('Chart may only manage app resources, never DB/Secret/RBAC/GitOps policy')
        found.add((kind,name))
        if kind=='Deployment':
            assert obj['spec']['template']['spec']['containers'][0]['image']==images[name]
            assert obj['spec']['template']['metadata']['annotations']['fixly.dev/revision']==sha
            assert obj['spec']['replicas']==(1 if name=='backend' else 2)
            if name=='backend':assert obj['spec']['strategy']['type']=='Recreate'
        if kind=='Job':
            annotations=obj['metadata']['annotations']
            assert annotations['helm.sh/hook-delete-policy']=='hook-succeeded'
            assert obj['spec']['backoffLimit']==0
            if name.startswith('fixly-migrate'):
                assert annotations['helm.sh/hook']=='pre-install,pre-upgrade'
                assert obj['spec']['activeDeadlineSeconds']==240
                assert obj['spec']['template']['spec']['containers'][0]['image']==images['migration']
    assert found=={(kind,name) for kind,names in allowed.items() for name in names}

def main():
    parser=argparse.ArgumentParser();parser.add_argument('--output');parser.add_argument('--check',action='store_true');args=parser.parse_args()
    if args.check:
        repo='mustafa-bangash/fixly-devops-project';sha='a'*40
        images={app:f'ghcr.io/{repo}-{app}@sha256:'+('b'*64) for app in APPS}
        with tempfile.TemporaryDirectory(prefix='fixly-chart-check-') as directory:
            build(Path(directory)/'chart','0.1.1',sha,images,repo)
        for bad_sha,bad_images,bad_repo in [
            ('a'*12,images,repo),
            (sha,{**images,'migration':''},repo),
            (sha,{**images,'backend':'ghcr.io/'+repo+'-backend:latest'},repo),
            (sha,images,'unauthorized/repository'),
        ]:
            try: values(bad_sha,bad_images,bad_repo)
            except ValueError: pass
            else: raise AssertionError('Invalid or incomplete release accepted')
        policy=next(yaml.safe_load_all((ROOT/'k8s/gitops/flux.yaml').read_text()))['spec']['verify']
        assert policy['provider']=='cosign' and 'secretRef' not in policy
        identity=policy['matchOIDCIdentity'][0]
        subject='https://github.com/Mustafa-bangash/Fixly-DevOps-Project/.github/workflows/cicd.yml@refs/heads/main'
        assert re.fullmatch(identity['issuer'],'https://token.actions.githubusercontent.com')
        assert re.fullmatch(identity['subject'],subject)
        for foreign in [subject.replace('refs/heads/main','refs/heads/feature'),subject.replace('cicd.yml','other.yml'),subject.replace('Mustafa-bangash/','attacker/'),subject.replace('refs/heads/main','refs/pull/1/merge')]:
            assert not re.fullmatch(identity['subject'],foreign)
        assert not re.fullmatch(identity['issuer'],'https://attacker.example')
        print('PASS: OIDC policy accepts exact main workflow and rejects foreign issuer/repository/workflow/branch/PR')
        print('PASS: chart schema, app-only ownership, digest/SHA binding, ordered hooks; incomplete/tagged/foreign releases rejected')
    else:
        if not args.output:parser.error('--output required')
        build(args.output,f"0.{os.environ['GITHUB_RUN_NUMBER']}.{os.environ['GITHUB_RUN_ATTEMPT']}",os.environ['GITHUB_SHA'],{app:os.environ[app.upper()+'_IMAGE'] for app in APPS},os.environ['GITHUB_REPOSITORY'])
if __name__=='__main__': main()
