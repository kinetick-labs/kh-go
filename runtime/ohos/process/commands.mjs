// One manifest used by the executor, the O6 capability protocol, and the bash tool description.
export const shellCommands = Object.freeze([
  'echo', 'cat', 'printf', 'ls', 'mkdir', 'mktemp', 'rmdir', 'touch', 'rm',
  'cp', 'mv', 'ln', 'chmod', 'pwd', 'readlink', 'head', 'tail', 'wc', 'stat',
  'grep', 'fgrep', 'egrep', 'rg', 'git', 'sed', 'awk', 'sort', 'uniq', 'comm', 'cut',
  'paste', 'tr', 'rev', 'nl', 'fold', 'expand', 'unexpand', 'strings', 'split',
  'column', 'join', 'tee', 'find', 'basename', 'dirname', 'tree', 'du', 'env',
  'printenv', 'alias', 'unalias', 'history', 'xargs', 'true', 'false', 'yes',
  'clear', 'bash', 'sh', 'jq', 'base64', 'diff', 'date', 'sleep', 'timeout',
  'seq', 'expr', 'md5sum', 'sha1sum', 'sha256sum', 'file', 'help', 'which',
  'tac', 'hostname', 'od', 'gzip', 'gunzip', 'zcat', 'time', 'whoami', 'node',
]);

export const subprocessCommands = Object.freeze(['bash', 'sh', 'rg', 'git', 'node']);
export const unavailableMessage = 'This command is unavailable on HarmonyOS itself; connect a computer to run it';

export const capabilities = Object.freeze({
  kind: 'virtual',
  commands: shellCommands,
  // Completed outer shell statements are delivered piece by piece; single commands and the inside of compound statements are still buffered.
  streamingOutput: true,
  stdin: 'batch',
  pty: false,
  processSpawn: false,
  // Runtime instances additionally require the inherited product preload.
  nodeScripts: 'worker-rebased',
  python: false,
  wasm: false,
});
