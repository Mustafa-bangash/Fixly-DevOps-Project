// Run from repository root. Keep credentials out of argv and deployment output.
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { randomBytes } from 'node:crypto';
import { parseEnv } from 'node:util';
import { execFileSync } from 'node:child_process';
import { kubectlCommand, kubectlArgs } from './kubectl.mjs';
import { kubernetesNginx } from './nginx.mjs';

const read = path => readFileSync(path, 'utf8').replaceAll('\r\n', '\n');
const kubectl = (args, input) => execFileSync(kubectlCommand[0], [...kubectlCommand.slice(1), ...kubectlArgs, ...args], { input, encoding: 'utf8' });
function prepareEnv() {
  const file = '.env.k8s';
  if (!existsSync(file)) {
    if (kubectl(['get', 'pvc/postgres-data', 'secret/db-passwords', '--ignore-not-found', '-o', 'name']).trim()) {
      throw Error('Restore .env.k8s for the existing database before deploying.');
    }
    const template = read('.env.docker.example').replace(/^(FRONTEND_PORT|CLIENT_URL|JWT_EXPIRES_IN)=.*\n/gm, '');
    writeFileSync(file, template.replace(/^(POSTGRES_PASSWORD|APP_DB_PASSWORD|JWT_SECRET)=$/gm,
      key => key + randomBytes(32).toString('hex')), { flag: 'wx', mode: 0o600 });
  }
  const env = parseEnv(read(file));
  const { POSTGRES_PASSWORD, APP_DB_PASSWORD, JWT_SECRET } = env;
  for (const value of [POSTGRES_PASSWORD, APP_DB_PASSWORD, JWT_SECRET]) {
    if (!/^[a-f0-9]{64}$/i.test(value ?? '')) throw Error('Expected generated 64-character hex secrets.');
  }
  // Updating a Secret does not rotate passwords inside an initialized PostgreSQL volume.
  const existing = kubectl(['get', 'secret/db-passwords', '--ignore-not-found', '-o', 'json']);
  if (existing) {
    const { data } = JSON.parse(existing);
    for (const key of ['POSTGRES_PASSWORD', 'APP_DB_PASSWORD']) {
      if (data?.[key] !== Buffer.from(env[key]).toString('base64')) {
        throw Error('Database credentials differ from the cluster. Restore the matching .env.k8s before deployment.');
      }
    }
  }
  return env;
}

function apply(kind, name, entries) {
  const data = kind === 'Secret'
    ? Object.fromEntries(Object.entries(entries).map(([k,v]) => [k, Buffer.from(v).toString('base64')]))
    : entries;
  const manifest = { apiVersion: 'v1', kind, metadata: { name, namespace: 'fixly' }, data };
  kubectl(['apply', '--server-side', '-f', '-'], JSON.stringify(manifest));
}
if (!process.argv.includes('--config-only')) {
  const env = prepareEnv();
  const { POSTGRES_PASSWORD, APP_DB_PASSWORD, JWT_SECRET } = env;
  apply('Secret', 'db-passwords', { POSTGRES_PASSWORD, APP_DB_PASSWORD });
  apply('Secret', 'database-url', { DATABASE_URL: `postgresql://fixly_app:${APP_DB_PASSWORD}@db:5432/fixly_docker` });
  const backend = { JWT_SECRET };
  for (const key of ['BREVO_API_KEY','BREVO_SENDER_EMAIL','CLOUDINARY_CLOUD_NAME','CLOUDINARY_API_KEY','CLOUDINARY_API_SECRET']) {
    backend[key] = env[key] || '';
  }
  apply('Secret', 'backend-secrets', backend);
}
apply('ConfigMap', 'postgres-init', { '10-fixly.sh': read('docker/postgres-init.sh') });
apply('ConfigMap', 'nginx', { 'default.conf': kubernetesNginx(read('docker/nginx.conf')) });
