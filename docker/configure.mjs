// Create disposable local configuration without printing credentials.
import { readFileSync, writeFileSync } from 'node:fs';
import { randomBytes } from 'node:crypto';

let config = readFileSync(new URL('../.env.docker.example', import.meta.url), 'utf8').replaceAll('\r\n', '\n');
for (const key of ['POSTGRES_PASSWORD', 'APP_DB_PASSWORD', 'JWT_SECRET']) {
  config = config.replace(`${key}=\n`, `${key}=${randomBytes(32).toString('hex')}\n`);
}
writeFileSync(new URL('../.env', import.meta.url), config, { flag: 'wx', mode: 0o600 });
console.log('Created ignored root .env with independent random local secrets. Existing files are never overwritten.');
