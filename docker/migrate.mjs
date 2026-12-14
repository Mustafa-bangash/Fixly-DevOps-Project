import { spawnSync } from 'node:child_process';
import { seedCategories } from '../prisma/seedCategories.js';

// This entrypoint is only shipped in the one-shot migration image. Never use a
// host DATABASE_URL here: Compose supplies its isolated db service explicitly.
const url = new URL(process.env.DATABASE_URL);
if (url.hostname !== 'db' || url.port !== '5432' || url.username !== 'fixly_app' || url.pathname !== '/fixly_docker') {
  throw new Error('Docker initialization requires db/fixly_docker.');
}
const result = spawnSync('./node_modules/.bin/prisma', ['migrate', 'deploy', '--config', 'prisma7.config.ts'], { stdio: 'inherit' });
if (result.status !== 0) process.exit(result.status || 1);
const { prisma } = await import('../src/config/prisma.js');
try {
  // Reuse idempotent catalog logic; retain the original CLI's localhost guard.
  console.log('Docker category seed:', await seedCategories(prisma));
} finally {
  await prisma.$disconnect();
}
