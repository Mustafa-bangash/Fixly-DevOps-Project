import test from 'node:test';
import assert from 'node:assert/strict';
import express from 'express';
import { diagnosticsRouter } from '../../src/routes/diagnosticsRoutes.js';

test('public diagnostics return liveness and release without credentials or external services', async (t) => {
  const app = express();
  app.use(diagnosticsRouter);
  const server = app.listen(0, '127.0.0.1');
  await new Promise(resolve => server.once('listening', resolve));
  t.after(() => new Promise(resolve => server.close(resolve)));
  const base = `http://127.0.0.1:${server.address().port}`;
  for (const [path, expected] of [['/health', { status: 'ok' }], ['/version', { version: 'v1.0.0' }]]) {
    const response = await fetch(base + path);
    assert.equal(response.status, 200);
    assert.equal(response.headers.get('cache-control'), 'no-store');
    assert.deepEqual(await response.json(), expected);
  }
});
