import assert from 'node:assert/strict';
import { registerHooks } from 'node:module';
import { join, resolve } from 'node:path';
import test from 'node:test';
import { pathToFileURL } from 'node:url';

test('The Web tool loads Turndown, Domino, and GFM only on the first HTML conversion', {
  skip: !process.env.DSH_PREFIX && 'DSH_PREFIX with overlay applied is required',
}, async t => {
  const loaded = new Set();
  const hook = registerHooks({
    load(url, context, next) {
      const result = next(url, context);
      const match = /\/node_modules\/(turndown|@mixmark-io\/domino|@joplin\/turndown-plugin-gfm)\//.exec(url);
      if (match) loaded.add(match[1]);
      return result;
    },
  });
  t.after(() => hook.deregister());
  const file = join(resolve(process.env.DSH_PREFIX), 'node_modules/@deepseek-ai/dsh-tool-web/lib/index.js');
  const { formatFetchOutput } = await import(pathToFileURL(file));
  const response = (kind, content) => ({
    url: 'https://example.org/', statusCode: 200, body: { kind, content }, truncated: false,
  });
  assert.match(formatFetchOutput(response('text', '<b>Original text</b>'), 4096), /<b>Original text<\/b>/);
  assert.equal(loaded.size, 0);
  assert.match(formatFetchOutput(response('html', '<h1>Title</h1>'), 4096), /# Title/);
  assert.deepEqual([...loaded].sort(), ['@joplin/turndown-plugin-gfm', '@mixmark-io/domino', 'turndown']);
});
