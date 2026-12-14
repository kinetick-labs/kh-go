import assert from 'node:assert/strict';
import { join, resolve } from 'node:path';
import test from 'node:test';
import { pathToFileURL } from 'node:url';
import { runInNewContext } from 'node:vm';

const prefix = process.env.DSH_TEST_PREFIX ?? process.env.DSH_PREFIX;
const options = { skip: !prefix && '"Please set DSH_PREFIX to point to the real engine"' };
const api = prefix ? await import(pathToFileURL(join(resolve(prefix),
  'node_modules/@deepseek-ai/dsh-tools/lib/index.js'))) : null;

test('"Scalar validation reuses rule pairs instead of opening array iterators item by item"', options, t => {
  const iterate = Array.prototype[Symbol.iterator];
  const keywords = new Set(['properties', 'required', 'additionalProperties', 'items', 'enum', 'const']);
  let pairs = 0;
  Array.prototype[Symbol.iterator] = function () {
    if (this.length === 2 && keywords.has(this[0]) && Array.isArray(this[1])) pairs++;
    return iterate.call(this);
  };
  try {
    api.assertSupportedJsonSchema({ type: 'integer', enum: [1, 2], const: 1 });
  } finally {
    Array.prototype[Symbol.iterator] = iterate;
  }
  t.diagnostic(`keyword pair iterators=${pairs}`);
  assert.equal(pairs, 0);
});

test('"Plain objects and arrays in this realm avoid native function source conversion"', options, t => {
  const toString = Function.prototype.toString;
  let conversions = 0;
  Function.prototype.toString = function () {
    if (this === Object || this === Array) conversions++;
    return toString.call(this);
  };
  let record, array;
  try {
    record = api.isPlainJsonRecord({ value: 1 });
    array = api.isPlainJsonArray([1, 2]);
  } finally {
    Function.prototype.toString = toString;
  }
  assert.equal(record, true);
  assert.equal(array, true);
  t.diagnostic(`local intrinsic conversions=${conversions}`);
  assert.equal(conversions, 0);
});

test('"Validation of cross-realm native constructors, decorated arrays, and forged prototypes preserves the original semantics"', options, () => {
  const foreign = runInNewContext('({record: {value: 1}, array: [1, 2], schema: {type:"array",items:{type:"integer"}}})');
  assert.equal(api.isPlainJsonRecord(foreign.record), true);
  assert.equal(api.isPlainJsonArray(foreign.array), true);
  api.assertSupportedJsonSchema(foreign.schema);
  assert.equal(api.isPlainJsonRecord(Object.create(null)), true);
  assert.equal(api.isPlainJsonRecord(new (class Custom {})()), false);
  assert.equal(api.isPlainJsonArray(new (class Custom extends Array {})(1, 2)), false);
  assert.equal(api.isPlainJsonArray([, 1]), false);
  assert.equal(api.isPlainJsonArray(Object.assign([1], { extra: true })), false);
  const counterfeit = Object.create(null);
  Object.defineProperty(counterfeit, 'constructor', { value: Object });
  assert.equal(api.isPlainJsonRecord(Object.create(counterfeit)), false);
  assert.equal(api.isPlainJsonRecord(new Proxy({}, { getPrototypeOf() { throw new Error('blocked'); } })), false);
  assert.throws(() => api.assertSupportedJsonSchema({ type: 'integer', items: {} }), error =>
    error.violations.includes('schema.items is not supported on type "integer"'));
  assert.throws(() => api.assertSupportedJsonSchema({ type: 'array', enum: [1] }), error =>
    error.violations.includes('schema.enum is not supported on type "array"'));
});
