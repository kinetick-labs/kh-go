import { parentPort, workerData } from 'node:worker_threads';
import { readFileSync } from 'node:fs';
import { constants } from 'node:os';
const module = { exports: {} };
process.dlopen(module, workerData.addon, constants.dlopen.RTLD_NOW | constants.dlopen.RTLD_GLOBAL);
const native = module.exports;
native.initialize(workerData.home, workerData.paths);
const platform = readFileSync(new URL('./platform.py', import.meta.url), 'utf8');
parentPort.postMessage({ ready: true });
parentPort.on('message', ({ source, context, close }) => {
  if (close) { parentPort.close(); return; }
  parentPort.postMessage({ started: true });
  const pending = { stdout: [], stderr: [] }, sizes = { stdout: 0, stderr: 0 };
  let total = 0, emitted = false, last = performance.now();
  const flush = () => {
    for (const stream of ['stdout', 'stderr']) if (sizes[stream]) {
      parentPort.postMessage({ stream, chunk: Buffer.concat(pending[stream], sizes[stream]) });
      pending[stream] = []; sizes[stream] = 0;
    }
    emitted = true; last = performance.now();
  };
  const output = (stream, chunk) => {
    total += chunk.length;
    if (total > 16 * 1024 * 1024) throw Object.assign(new Error('Python output exceeds 16 MiB; use App Linux for larger output'), { code: 'ERR_OHOS_PYTHON_OUTPUT_LIMIT' });
    pending[stream].push(chunk); sizes[stream] += chunk.length;
    if (!emitted || sizes[stream] >= 16384 || performance.now() - last >= 10) flush();
  };
  try {
    const encoded = JSON.stringify(JSON.stringify(context));
    // Execute host adaptation and user code with explicit fresh __main__ globals.
    const program = `import json,types,sys\n${platform}\n_kh_context=json.loads(${encoded})\n_kh_install(_kh_context)\n` +
      `_kh_main=types.ModuleType('__main__')\nsys.modules['__main__']=_kh_main\n` +
      `if 'scriptFile' in _kh_context: _kh_main.__file__=_kh_context['scriptFile']\n` +
      `exec(compile(json.loads(${JSON.stringify(JSON.stringify(source))}), _kh_context['filename'], 'exec'), _kh_main.__dict__)\n`;
    const result = JSON.parse(native.run(program, 30000,
      output));
    flush(); parentPort.postMessage({ result });
  } catch (error) { flush(); parentPort.postMessage({ error: error.message, code: error.code }); }
});
