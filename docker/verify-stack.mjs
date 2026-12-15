// Non-destructive stack smoke check (database queries are read-only). Run from the repository root with Node >=22.
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';

const project = process.env.COMPOSE_PROJECT_NAME || 'fixly-phase2';
const origin = process.env.FIXLY_TEST_ORIGIN || 'http://localhost:8080';
function execService(service, ...args) {
  const kubernetes = process.argv.includes('--minikube');
  const command = kubernetes
    ? ['kubectl', '--context', 'minikube', '-n', 'fixly', 'exec', 'deployment/' + service, '--']
    : ['docker', 'compose', '-p', project, 'exec', '-T', service];
  const result = spawnSync(command[0], [...command.slice(1), ...args], { encoding: 'utf8' });
  if (result.status !== 0) throw new Error(result.stderr || 'Service command failed');
  return result.stdout.trim();
}
for (const service of ['backend', 'frontend']) {
  const uid = execService(service, 'id', '-u');
  assert.notEqual(uid, '0', `${service} must not run as root`);
}
const database = execService('backend', 'node', '--input-type=module', '-e', `
  import { prisma } from './src/config/prisma.js';
  try {
    const [role] = await prisma.$queryRawUnsafe("SELECT current_user AS name, rolsuper, current_setting('server_version_num')::int AS version, getdatabaseencoding() AS encoding FROM pg_roles WHERE rolname = current_user");
    const count = await prisma.serviceCategory.count();
    const [migration] = await prisma.$queryRawUnsafe('SELECT count(*)::int AS count FROM _prisma_migrations WHERE finished_at IS NOT NULL AND rolled_back_at IS NULL');
    console.log(JSON.stringify({ role, count, migrations: migration.count, mode: process.env.NODE_ENV, verification: process.env.PROVIDER_BID_VERIFICATION_REQUIRED, preview: process.env.JOB_JOURNEY_PREVIEW_ENABLED }));
  } finally { await prisma.$disconnect(); }
`);
const db = JSON.parse(database);
assert.equal(db.role.name, 'fixly_app');
assert.equal(db.role.rolsuper, false);
assert.ok(db.role.version >= 180000, 'catalog requires PostgreSQL 18+');
assert.equal(db.role.encoding, 'UTF8');
assert.equal(db.mode, 'production');
assert.equal(db.verification, 'true');
assert.equal(db.preview, 'false');
assert.ok(db.count >= 8, 'canonical categories must be seeded');
assert.ok(db.migrations > 0, 'migrations must be deployed');
for (const path of ['/', '/provider/onboarding', '/customer/dashboard']) {
  const response = await fetch(origin + path);
  assert.equal(response.status, 200, path);
  assert.match(response.headers.get('content-type'), /text\/html/);
  const html = await response.text();
  assert.match(html, /id="root"/);
  const asset = html.match(/src="([^"]+\.js)"/);
  assert.ok(asset, 'built JS asset must be referenced');
  assert.equal((await fetch(origin + asset[1])).status, 200);
}
for (const [path, expected] of [['/health', { status: 'ok' }], ['/version', { version: 'v1.0.0' }]]) {
  const response = await fetch(origin + path);
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), expected);
}
assert.equal((await fetch(origin + '/api/auth/me')).status, 401, 'anonymous requests stay unauthorized');
const logout = await fetch(origin + '/api/auth/logout', { method: 'POST' });
assert.equal(logout.status, 200);
const cookie = logout.headers.get('set-cookie') || '';
for (const flag of [/HttpOnly/i, /Secure/i, /SameSite=Lax/i]) assert.match(cookie, flag);
const polling = await fetch(origin + '/socket.io/?EIO=4&transport=polling');
assert.equal(polling.status, 200);
assert.match(await polling.text(), /^0\{/);
await new Promise((resolve, reject) => {
  const socket = new WebSocket(origin.replace(/^http/, 'ws') + '/socket.io/?EIO=4&transport=websocket');
  const timer = setTimeout(() => { socket.close(); reject(new Error('WebSocket handshake timed out')); }, 10000);
  socket.onmessage = event => {
    try {
      const packet = String(event.data);
      if (packet.startsWith('0{')) { socket.send('40'); return; }
      assert.match(packet, /^44/, 'anonymous Socket.IO namespace connection must be rejected');
      clearTimeout(timer); socket.close(); resolve();
    }
    catch (error) { clearTimeout(timer); socket.close(); reject(error); }
  };
  socket.onerror = () => { clearTimeout(timer); reject(new Error('WebSocket handshake failed')); };
});
console.log('PASS: non-root services, PostgreSQL/Prisma, category seed, migrations, SPA/assets, API authorization, health/version, Socket.IO polling and WebSocket.');
console.log(`Database: ${db.count} categories, ${db.migrations} applied migrations.`);
