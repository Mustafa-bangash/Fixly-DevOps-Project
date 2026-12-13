import { Router } from 'express';
import { readFileSync } from 'node:fs';

const { version } = JSON.parse(readFileSync(new URL('../../package.json', import.meta.url), 'utf8'));
export const diagnosticsRouter = Router();
// Liveness only: no database or third-party requests and no environment disclosure.
diagnosticsRouter.get('/health', (_request, response) => {
  response.set('Cache-Control', 'no-store').json({ status: 'ok' });
});
diagnosticsRouter.get('/version', (_request, response) => {
  response.set('Cache-Control', 'no-store').json({ version: `v${version}` });
});
