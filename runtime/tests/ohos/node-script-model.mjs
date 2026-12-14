// The normal real KH Go five-tool/two-approval round, with its bash step executing
// the actual Node backend. The model peer remains deterministic test input.
import { writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { startFakeModel as standardModel } from '../../ohos/sim/fake-model.mjs';

export async function startFakeModel(workspace) {
  await writeFile(join(workspace, 'Relative dependency.mjs'), 'export default "relative-module-ok";');
  await writeFile(join(workspace, 'Worker script.mjs'), `
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import { spawn } from 'node:child_process';
import value from './relative-dependency.mjs';
assert.equal(process.cwd(), ${JSON.stringify(workspace)});
assert.equal(import.meta.main, true);
assert.equal(value, 'relative-module-ok');
assert.equal(readFileSync('Chinese test.txt', 'utf8'), 'Modified content\\n');
assert.deepEqual(process.argv.slice(2), ['Chinese parameter']);
assert.equal(process.env.NODE_ROUND_VALUE, 'Environment value');
assert.equal(typeof WebAssembly, 'undefined');
assert(process.execArgv.includes('--jitless'));
assert.throws(() => spawn('must-not-execute'), { code: 'ERR_OHOS_CHILD_PROCESS_UNAVAILABLE' });
writeFileSync('node-observation.json', JSON.stringify({ cwd: process.cwd(), argv: process.argv.slice(2),
  value, main: import.meta.main, jitless: process.execArgv.includes('--jitless'), wasm: typeof WebAssembly,
  nodeVersion: process.versions.node, platform: process.platform, environment: process.env.NODE_ROUND_VALUE }) + '\\n');
process.stdout.write('shell-ok\\n');
`);
  return standardModel(workspace, { bashCommand: "NODE_ROUND_VALUE='env value' node 'Worker script.mjs' 'Chinese argument'" });
}
