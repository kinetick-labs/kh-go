import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { join, resolve } from 'node:path';
import test from 'node:test';
import { pathToFileURL } from 'node:url';

const prefix = process.env.DSH_TEST_PREFIX ?? process.env.DSH_PREFIX;
test('Default and explicit runtime versions are each verified once in the plugin compatibility check', {
  skip: !prefix && 'Please set DSH_PREFIX to point to the prepared engine',
}, async t => {
  const boot = join(resolve(prefix), 'node_modules/@deepseek-ai/dsh-app-boot/lib/index.js');
  const { evaluatePluginCompatibility } = await import(pathToFileURL(boot));
  const valid = t.mock.method(createRequire(boot)('semver'), 'valid');
  assert.equal(evaluatePluginCompatibility({}), undefined);
  assert.equal(valid.mock.callCount(), 1);
  assert.equal(evaluatePluginCompatibility({}, {}, 'v1.2.3+build'), undefined);
  assert.equal(valid.mock.callCount(), 2);
});
