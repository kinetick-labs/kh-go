// CI filesystems can race a recursive cleanup against a just-closed writer.
// Retry only the transient directory-removal errors; every assertion stands.
import fs from 'node:fs';
import { syncBuiltinESMExports } from 'node:module';

const RETRYABLE = new Set(['ENOTEMPTY', 'EBUSY']);
const originalRm = fs.promises.rm;

fs.promises.rm = async function rmWithCleanupRetry(path, options) {
  if (options?.recursive !== true) return originalRm.call(this, path, options);
  for (let attempt = 0; ; attempt++) {
    try {
      return await originalRm.call(this, path, options);
    } catch (error) {
      if (attempt >= 40 || !RETRYABLE.has(error?.code)) throw error;
      await new Promise(resolve => setTimeout(resolve, 25));
    }
  }
};

syncBuiltinESMExports();
