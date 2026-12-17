// One conversion for operator bootstrap and release chart packaging. No credentials.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
export function kubernetesNginx(source) {
  const nginx = source.replace(/    # Docker DNS.*\n    resolver .*\n    set \$api .*\n/, '')
    .replaceAll('proxy_pass $api$request_uri;', 'proxy_pass http://backend:5000;');
  if (nginx.includes('127.0.0.11') || nginx.includes('$api')) throw Error('Review Docker DNS settings.');
  return nginx;
}
if (process.argv[1] === fileURLToPath(import.meta.url)) {
  process.stdout.write(kubernetesNginx(readFileSync(new URL('../docker/nginx.conf', import.meta.url), 'utf8')));
}
