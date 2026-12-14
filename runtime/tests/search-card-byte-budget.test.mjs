import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { join, resolve } from 'node:path';
import test from 'node:test';
import { pathToFileURL } from 'node:url';

const prefix = process.env.DSH_TEST_PREFIX ?? process.env.DSH_PREFIX;

test('When the search card exceeds the byte budget, encode the whole card only once', { skip: !prefix && 'Missing engine prefix' }, async t => {
  const require = createRequire(join(resolve(prefix), 'package.json'));
  const { applyGrepTool } = await import(pathToFileURL(require.resolve('@deepseek-ai/dsh-tool-fs-search')));
  let tool;
  const caps = { maxMatches: 10, maxLineBytes: 2000, maxMetaBytes: 65536 };
  applyGrepTool({
    tools: { register(value) { tool = value; } },
    systemPrompt: { section() {}, getSectionOrder() { return 0; } },
    inject() {}, // No exec-host service in this presentation-only fixture.
    on() {},
  }, caps);
  const matches = ['First', '😀', 'Quote" mark', 'End'].map((line, i) => ({ path: 'File' + i, lineNumber: 1, line }));
  const project = () => tool.output.presentationMeta({}, { matches });
  const full = project();
  const expected = { ...full, files: full.files.slice(0, 2), truncated: true };
  caps.maxMetaBytes = Buffer.byteLength(JSON.stringify(expected));
  const stringify = t.mock.method(JSON, 'stringify');
  const actual = project();
  const cardEncodings = stringify.mock.calls.filter(call => call.arguments[0]?.shape === 'matches').length;
  stringify.mock.restore();
  assert.deepEqual(actual, expected);
  assert.equal(cardEncodings, 1);
});
