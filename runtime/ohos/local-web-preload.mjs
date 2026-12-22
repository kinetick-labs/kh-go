import { isMainThread } from 'node:worker_threads';
import { fileURLToPath } from 'node:url';

// Workers inherit the sole preload; only the Host's local CLI prepares a profile.
const entry = fileURLToPath(new URL('../../node_modules/@kinetick-labs/kh/lib/bin.js', import.meta.url));
const safe = process.argv[2] === '--profile' && process.argv[3] === 'kh-app-safe'
  && process.argv[4] === '--from-default-profile' && process.argv[5] === 'web';
if (isMainThread && process.platform === 'openharmony' && process.argv[1] === entry
    && (process.argv[2] === 'web' || safe)) {
  await import('./local-web.mjs');
}
