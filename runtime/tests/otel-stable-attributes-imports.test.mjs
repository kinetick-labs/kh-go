import assert from 'node:assert/strict';
import { createRequire, registerHooks } from 'node:module';
import { join, resolve } from 'node:path';
import test from 'node:test';

const prefix = process.env.DSH_TEST_PREFIX ?? process.env.DSH_PREFIX;
test('"OTel’s Node SDK reads stable attributes without loading the public aggregate entry point"', {
  skip: !prefix && '"Please set DSH_PREFIX to point to the prepared engine"',
}, () => {
  const require = createRequire(join(resolve(prefix), 'package.json'));
  const entries = [];
  const hook = registerHooks({
    load(url, context, next) {
      if (url.includes('/@opentelemetry/semantic-conventions/dist/')) entries.push(url.split('/').at(-1));
      return next(url, context);
    },
  });
  try {
    require('@opentelemetry/sdk-logs');
    assert.deepEqual(entries, ['stable_attributes.cjs']);
  } finally { hook.deregister(); }
});
