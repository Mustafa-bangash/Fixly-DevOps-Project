// Dependency-free syntax lint for all maintained backend JavaScript.
import { readdir } from 'node:fs/promises';
import { spawnSync } from 'node:child_process';

let count = 0;
async function check(directory) {
  for (const entry of await readdir(directory, { withFileTypes: true })) {
    const path = `${directory}/${entry.name}`;
    if (entry.isDirectory() && entry.name !== 'generated') await check(path);
    else if (entry.isFile() && path.endsWith('.js')) {
      const result = spawnSync(process.execPath, ['--check', path], { stdio: 'inherit' });
      if (result.error) throw result.error;
      if (result.status !== 0) process.exitCode = 1;
      count++;
    }
  }
}
for (const directory of ['src', 'test', 'scripts', 'prisma']) await check(directory);
console.log(`Syntax checked ${count} JavaScript files.`);
