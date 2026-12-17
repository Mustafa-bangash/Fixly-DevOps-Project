// Runs inside the shipped backend image. No host exec or application Secret API access.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import https from 'node:https';
import bcrypt from 'bcrypt';
import sharp from 'sharp';
import { prisma } from '/app/src/config/prisma.js';
const sa = '/var/run/secrets/kubernetes.io/serviceaccount/';
const request = async (url, options = {}) => fetch(url, { ...options, signal: AbortSignal.timeout(10000) });
function deployment(name) {
  return new Promise((resolve, reject) => {
    const req = https.get(`https://${process.env.KUBERNETES_SERVICE_HOST}:${process.env.KUBERNETES_SERVICE_PORT}/apis/apps/v1/namespaces/fixly/deployments/${name}`, {
      ca: readFileSync(sa + 'ca.crt'),
      headers: { Authorization: 'Bearer ' + readFileSync(sa + 'token', 'utf8') }, timeout: 10000
    }, response => {
      let body = ''; response.on('data', c => { body += c; });
      response.on('end', () => {
        try { assert.equal(response.statusCode, 200); resolve(JSON.parse(body)); } catch (e) { reject(e); }
      });
    });
    req.on('timeout', () => req.destroy(new Error('Kubernetes verification timed out')));
    req.on('error', reject);
  });
}
try {
  assert.notEqual(process.getuid(), 0);
  for (const name of ['backend', 'frontend']) {
    const d = await deployment(name), count = name === 'backend' ? 1 : 2;
    assert.equal(d.spec.template.spec.containers[0].image, process.env[`EXPECTED_${name.toUpperCase()}_IMAGE`]);
    assert.equal(d.spec.template.metadata.annotations['fixly.dev/revision'], process.env.EXPECTED_REVISION);
    assert.equal(d.spec.replicas, count);
    assert.equal(d.status.readyReplicas, count);
    assert.equal(d.status.updatedReplicas, count);
    assert.ok(d.status.observedGeneration >= d.metadata.generation);
    assert.equal(d.spec.template.spec.automountServiceAccountToken, false);
  }
  console.log('PASS: desired images, commit, ready updated replicas and token isolation');
  const hash = await bcrypt.hash('synthetic-native-probe', 4);
  assert.equal(await bcrypt.compare('synthetic-native-probe', hash), true);
  const png = await sharp({ create: { width: 2, height: 2, channels: 3, background: '#123456' } }).png().toBuffer();
  const { info } = await sharp(png).jpeg().toBuffer({ resolveWithObject: true });
  assert.equal(info.format, 'jpeg');
  const [role] = await prisma.$queryRawUnsafe("SELECT current_user AS name, rolsuper, current_setting('server_version_num')::int AS version FROM pg_roles WHERE rolname=current_user");
  assert.equal(role.name, 'fixly_app'); assert.equal(role.rolsuper, false); assert.ok(role.version >= 180000);
  const count = await prisma.serviceCategory.count(); assert.ok(count >= 8);
  const [migration] = await prisma.$queryRawUnsafe('SELECT count(*)::int AS count FROM _prisma_migrations WHERE finished_at IS NOT NULL AND rolled_back_at IS NULL');
  assert.ok(migration.count > 0);
  console.log('PASS: native modules, non-superuser DB, categories and migrations');
  const origin = 'http://frontend:8080';
  for (const host of [origin, 'http://backend:5000']) {
    for (const [path, expected] of [['/health', { status: 'ok' }], ['/version', { version: process.env.EXPECTED_VERSION }]]) {
      const response = await request(host + path); assert.equal(response.status, 200);
      assert.deepEqual(await response.json(), expected);
    }
  }
  for (const path of ['/', '/provider/onboarding', '/customer/dashboard']) {
    const response = await request(origin + path); assert.equal(response.status, 200);
    const html = await response.text(); assert.match(html, /id="root"/);
    const asset = html.match(/src="([^"]+\.js)"/); assert.ok(asset);
    assert.equal((await request(origin + asset[1])).status, 200);
  }
  assert.equal((await request(origin + '/api/auth/me')).status, 401);
  const logout = await request(origin + '/api/auth/logout', { method: 'POST' }); assert.equal(logout.status, 200);
  for (const flag of [/HttpOnly/i, /Secure/i, /SameSite=Lax/i]) assert.match(logout.headers.get('set-cookie') || '', flag);
  assert.match(await (await request(origin + '/socket.io/?EIO=4&transport=polling')).text(), /^0\{/);
  await new Promise((resolve, reject) => {
    const socket = new WebSocket('ws://frontend:8080/socket.io/?EIO=4&transport=websocket');
    const timer = setTimeout(() => { socket.close(); reject(new Error('Socket timed out')); }, 10000);
    socket.onmessage = event => {
      const packet = String(event.data);
      if (packet.startsWith('0{')) { socket.send('40'); return; }
      try { assert.match(packet, /^44/); clearTimeout(timer); socket.close(); resolve(); }
      catch (error) { clearTimeout(timer); socket.close(); reject(error); }
    };
    socket.onerror = () => { clearTimeout(timer); socket.close(); reject(new Error('Socket failed')); };
  });
  console.log('PASS: release health/version, SPA/assets, authorization/cookies, Socket.IO');
} catch (error) {
  // Never dump DB errors, environment, tokens or connection strings in hook logs.
  console.error('Release verification failed:', error.name);
  process.exitCode = 1;
} finally { await prisma.$disconnect(); }
