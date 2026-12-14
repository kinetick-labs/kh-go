import { parentPort, workerData } from 'node:worker_threads';
import { Bash, defineCommand } from './build/just-bash/index.js';
import { createFilesystem } from './filesystem.mjs';
import { shellCommands, unavailableMessage } from './commands.mjs';
import { executeRg } from './rg.mjs';
import { createOwnedGitClient } from './owned-client.mjs';
import { createLinuxForwardClient } from './linux-forward.mjs';
import { executeGit } from './git.mjs';
import { createFetch } from '../net/fetch.mjs';
import { createHttpDispatcher } from '../net/dispatcher.mjs';
import { nodeCommand } from './node-command.mjs';
import { nodeScriptAvailable } from './node-script.mjs';

const { argv, cwd, roots, stdin, env, policy, linuxCommands = [] } = workerData;
const workspaceGrant = workerData.dshOhosWorkspaceGrants !== undefined;
const ownedGitClient = createOwnedGitClient(parentPort);
const linuxClient = createLinuxForwardClient(parentPort);
const filesystem = createFilesystem(roots, policy);
if (workspaceGrant && !(await filesystem.fs.stat(cwd)).isDirectory) throw Object.assign(new Error('ENOTDIR'), { code: 'ENOTDIR' });
const nodeAvailable = !workspaceGrant && nodeScriptAvailable();
const unsupportedGrantCommand = async () => ({ stdout: '', stderr:
  'ERR_WORKSPACE_SCOPE_UNSUPPORTED: Node scripts and owned-git are not yet connected to the directory lease\n', exitCode: 126 });
const unsupportedGrantLinux = async () => ({ stdout: '', stderr:
  'ERR_WORKSPACE_SCOPE_UNSUPPORTED: Linux commands are not yet connected to a user-authorized directory\n', exitCode: 126 });
const bash = new Bash({
  fs: filesystem.fs,
  cwd,
  env,
  commands: shellCommands.filter(name => name !== 'node' || nodeAvailable),
  python: false,
  javascript: false,
  defenseInDepth: false,
  customCommands: [
    defineCommand('rg', executeRg),
    defineCommand('git', async (args, context) => {
      if (workspaceGrant) return unsupportedGrantCommand();
      const dispatcher = createHttpDispatcher({ proxyEnv: Object.fromEntries(context.env) });
      try { return await executeGit(args, { ...context, ownedGit: ownedGitClient.api, fetch: createFetch(dispatcher) }); }
      finally { await dispatcher.destroy(); }
    }),
    ...(nodeAvailable ? [defineCommand('node', nodeCommand({ roots,
      workspaceRoots: [policy?.workspaceRoot ?? cwd], readOnly: policy?.mode === 'read-only' }))]
      : workspaceGrant ? [defineCommand('node', unsupportedGrantCommand)] : []),
    // Statement-buffered: each runs to completion as one job in the App's Linux.
    ...linuxCommands.map(name => defineCommand(name, workspaceGrant ? unsupportedGrantLinux : linuxClient.command(name))),
  ],
  executionLimits: { maxExecutionTimeMs: Infinity, maxOutputSize: 64 * 1024 * 1024 },
});
filesystem.seal();

const write = (stream, content, encoding) => content.length === 0 ? Promise.resolve() : new Promise((resolve, reject) => {
  stream.write(content, encoding, error => error ? reject(error) : resolve());
});
const deliver = result => {
  const encoding = result.stdoutKind === 'bytes' || result.stdoutEncoding === 'binary' ? 'latin1' : 'utf8';
  return Promise.all([write(process.stdout, result.stdout, encoding),
    write(process.stderr, result.stderr, result.stderrKind === 'bytes' ? 'latin1' : 'utf8')]);
};

try {
  // argv is passed through args as-is; the script is parsed by the interpreter only in a bash/sh -c syntax position.
  // A private build calls deliver only after the statement of that outer shell completes; internal pipes, substitutions,
  // Redirections and compound statements still complete routing first. The await write callback preserves real pipe backpressure.
  const result = await bash.exec(argv[0], {
    args: argv.slice(1), cwd, env, replaceEnv: true, stdin, rawScript: true,
    ohosStatementOutput: argv[0] === 'bash' || argv[0] === 'sh' ? deliver : undefined,
  });
  if (result.exitCode === 127 && !linuxClient.unavailable) result.stderr += result.stderrKind === 'bytes'
    ? Buffer.from(unavailableMessage + '\n').toString('latin1') : unavailableMessage + '\n';
  // Delivered statements have been removed from the private accumulator; only the undelivered tail such as exit/error remains here.
  await deliver(result);
  parentPort.postMessage({ exitCode: result.exitCode });
} catch (error) {
  parentPort.postMessage({ failure: { name: error.name, message: error.message, code: error.code, stack: error.stack } });
} finally {
  try { filesystem.close(); }
  finally { ownedGitClient.close(); linuxClient.close(); parentPort.close(); }
}
