import assert from 'node:assert/strict';
import { join, resolve } from 'node:path';
import test from 'node:test';
import { pathToFileURL } from 'node:url';

const prefix = process.env.DSH_TEST_PREFIX ?? process.env.DSH_PREFIX;
test('Reuse the keyword type table when validating scalar tool schemas', {
  skip: !prefix && 'Please set DSH_PREFIX to point to the prepared engine',
}, async t => {
  const file = join(resolve(prefix), 'node_modules/@deepseek-ai/dsh-tools/lib/index.js');
  const { assertSupportedJsonSchema } = await import(pathToFileURL(file));
  const entries = t.mock.method(Object, 'entries');
  assertSupportedJsonSchema({ type: 'integer', enum: [1, 2], const: 1 });
  assert.equal(entries.mock.callCount(), 0);
  assert.throws(() => assertSupportedJsonSchema({ type: 'integer', items: {} }), error =>
    error.violations.includes('schema.items is not supported on type "integer"'));
});
