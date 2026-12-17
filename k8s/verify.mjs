// Use a private ephemeral port so a running Compose UI cannot mask failures.
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { once } from 'node:events';

import { kubectlCommand, kubectlArgs } from './kubectl.mjs';
const forward = spawn(kubectlCommand[0], [
  ...kubectlCommand.slice(1), ...kubectlArgs, 'port-forward', '--address', '127.0.0.1', 'svc/frontend', ':8080'
], { stdio: ['ignore', 'pipe', 'pipe'], detached: process.platform !== 'win32' });
function stopForward() {
  try {
    if (process.platform === 'win32') forward.kill();
    else process.kill(-forward.pid, 'SIGTERM');
  } catch (error) { if (error.code !== 'ESRCH') throw error; }
}
// Windows may report TCP resets when fetch closes pooled connections.
// Keep the forwarding diagnostics available if a check actually fails.
let diagnostics = '';
forward.stderr.on('data', chunk => { diagnostics = (diagnostics + chunk).slice(-8192); });
let passed = false;
try {
  const timeout = setTimeout(stopForward, 30000);
  let port;
  for await (const chunk of forward.stdout.iterator({ destroyOnReturn: false })) {
    port = chunk.toString().match(/127\.0\.0\.1:(\d+)/)?.[1];
    if (port) break;
  }
  clearTimeout(timeout);
  forward.stdout.resume();
  if (!port) throw Error('Frontend port forwarding failed');
  const script = fileURLToPath(new URL('../docker/verify-stack.mjs', import.meta.url));
  const check = spawn(process.execPath, [script, '--minikube'], {
    stdio: 'inherit', env: { ...process.env, FIXLY_TEST_ORIGIN: 'http://127.0.0.1:' + port }
  });
  const [code] = await once(check, 'exit');
  passed = code === 0;
  process.exitCode = code ?? 1;
} finally {
  stopForward();
  if (!passed && diagnostics) console.error(diagnostics);
}
