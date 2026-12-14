import { isUtf8 } from 'node:buffer';
import { isRgFilesystemError, rgDiagnostic, selectRgFiles, validateRgGlobs } from './rg-select.mjs';
const unsupported = (detail, path) => ({ stdout: '', stderr: `rg: ${path === undefined ? '' : JSON.stringify(path) + ': '}HarmonyOS on this device does not yet support ${detail}; connect to a computer to run it\n`, exitCode: 2 });
const flags = new Set(['--files', '--json', '--no-ignore', '--hidden', '--case-sensitive', '--ignore-case', '-i', '-s', '-n', '--line-number', '-F', '--fixed-strings', '--text', '-a']);
// UTF-8 byte budget: check first, then expand into RE2JS's number[]; don't lower the original JSON output budget.
const maxJsonLineBytes = 4 * 1024 * 1024;

// Override KH Go's batch search template first; explicitly reject semantics not implemented equivalently—do not silently omit items.
async function executeRgBody(args, ctx) {
  const normalized = ['--case-sensitive'];
  const globs = [], paths = [], rawPatterns = [];
  let sort, nullPaths = false, literal = false, patternSeen = false;
  const options = [];
  for (let index = 0; index < args.length && args[index] !== '--'; index++) {
    if (['--regexp', '-e', '--glob', '-g', '--path-separator'].includes(args[index])) index++;
    else options.push(args[index]);
  }
  const files = options.includes('--files'), json = options.includes('--json');
  const fixed = options.includes('-F') || options.includes('--fixed-strings');
  const pattern = value => {
    rawPatterns.push(value);
    if (fixed) return value;
    if (!json && /(^|[^\\])(?:\\\\)*\\[wWdDsSbB]/.test(value)) throw new Error('Unicode regex character classes or word boundaries in non-JSON output');
    const mode = value.match(/^\(\?(-?i)\)/);
    if (mode) {
      normalized.push(mode[1] === 'i' ? '--ignore-case' : '--case-sensitive');
      value = value.slice(mode[0].length);
    }
    if (/\(\?[imsRUux-]/.test(value)) throw new Error('Local or combined regex flags');
    return value;
  };
  try {
    for (let index = 0; index < args.length; index++) {
      const arg = args[index];
      if (literal) { paths.push(arg); continue; }
      if (arg === '--') { literal = true; continue; }
      if (arg === '--no-config') continue;
      if (arg === '--sort=modified' || arg === '--sort=path') { sort = arg.slice(7); continue; }
      if (arg === '--null' || arg === '-0') { nullPaths = true; continue; }
      if (arg === '--path-separator' || arg.startsWith('--path-separator=')) {
        const value = arg === '--path-separator' ? args[++index] : arg.slice(17);
        if (value !== '/') return unsupported('Output path separator other than /');
        continue;
      }
      if (flags.has(arg)) { normalized.push(arg); continue; }
      if (arg.startsWith('--regexp=') || arg === '--regexp' || arg === '-e') {
        const value = arg.startsWith('--regexp=') ? arg.slice(9) : args[++index];
        if (value === undefined) return unsupported('regexp argument is missing a value');
        normalized.push(`--regexp=${pattern(value)}`); patternSeen = true; continue;
      }
      if (arg.startsWith('--glob=') || arg === '--glob' || arg === '-g') {
        const value = arg.startsWith('--glob=') ? arg.slice(7) : args[++index];
        if (value === undefined) return unsupported('Glob argument missing a value');
        globs.push(value); continue;
      }
      if (arg.startsWith('-')) return unsupported(`option ${arg}`);
      if (!files && !patternSeen) { normalized.push(`--regexp=${pattern(arg)}`); patternSeen = true; }
      else paths.push(arg);
    }
  } catch (error) { return unsupported(error.message); }
  if (sort && !files) return unsupported('Sort outside --files');
  if (nullPaths && !files) return unsupported('Output a NUL path separator outside --files');
  if (!files && !json && globs.some(value => !value.startsWith('!'))) return unsupported('Positive include glob for non-JSON output');
  normalized.push(...globs.map(value => `--glob=${value}`));
  for (const path of paths) {
    if (!files && !json && path.includes('\n')) return unsupported('Search path containing a newline');
    // just-bash 3.6.0 does not accept --; absolutize literal paths starting with a hyphen to prevent them from being parsed as options again.
    normalized.push(path.startsWith('-') ? ctx.fs.resolvePath(ctx.cwd, path) : path);
  }
  if (!files && !json && !options.includes('--text') && !options.includes('-a')) {
    for (const path of paths) {
      const absolute = ctx.fs.resolvePath(ctx.cwd, path);
      if ((await ctx.fs.stat(absolute)).isFile && (await ctx.fs.readFileBuffer(absolute)).includes(0)) return unsupported('Searches binary files by default; use --text explicitly');
    }
  }
  const result = files
    ? await listFiles({ ctx, options, globs, paths, sort, nullPaths })
    : json
    ? await searchJson({ ctx, normalized, options, rawPatterns, fixed, globs, paths })
    : await ctx.origCommand(normalized);
  if (result.stderr.includes('invalid regex:')) result.stderr = result.stderr.replace('invalid regex:', 'regex parse error:');
  if (result.exitCode !== 0 && result.stderr) result.exitCode = 2;
  return result;
}
// Private source build used only by this OHOS rg; does not modify the original npm package or other consumers, see runtime/ohos/process/README.md.
import { RE2JS } from './build/re2js-unicode.mjs';

// Reuse the same ordered glob/ignore walker as JSON search. Keep path records
// NUL-separated internally: a filename can contain newlines, including while
// --sort=modified gathers metadata. One vanished file must not erase its peers.
async function listFiles({ ctx, options, globs, paths, sort, nullPaths }) {
  validateRgGlobs(globs);
  if (sort === 'path') {
    // Native ascending path order preserves operands and sorts each directory
    // before descending; sorting complete paths changes the bounded prefix.
    const selected = await selectRgFiles(ctx, options, globs, paths.map(path => path === '.' ? './' : path), true);
    return { ...selected, stdout: nullPaths ? selected.stdout : selected.stdout.replaceAll('\0', '\n') };
  }
  const explicit = [], directories = [], diagnostics = [];
  for (const path of paths) {
    try {
      if ((await ctx.fs.stat(ctx.fs.resolvePath(ctx.cwd, path))).isFile) explicit.push(path);
      else directories.push(path === '.' ? './' : path);
    } catch (error) {
      if (!isRgFilesystemError(error)) throw error;
      diagnostics.push(rgDiagnostic(error));
    }
  }
  const selected = paths.length && !directories.length ? { stdout: '', stderr: '' }
    : await selectRgFiles(ctx, options, globs, directories);
  if (selected.stderr) diagnostics.push(selected.stderr);
  let listed = [...explicit, ...selected.stdout.split('\0').filter(Boolean)];
  if (sort === 'modified') {
    const facts = await Promise.all(listed.map(async path => {
      try {
        const stat = await ctx.fs.stat(ctx.fs.resolvePath(ctx.cwd, path));
        return { path, key: Buffer.from(path), mtime: stat.mtimeMs ?? +stat.mtime };
      } catch (error) {
        if (!isRgFilesystemError(error)) throw error;
        return { error: rgDiagnostic(error) };
      }
    }));
    for (const fact of facts) if (fact.error) diagnostics.push(fact.error);
    listed = facts.filter(fact => !fact.error)
      .sort((a, b) => a.mtime - b.mtime || Buffer.compare(a.key, b.key))
      .map(fact => fact.path);
  }
  const separator = nullPaths ? '\0' : '\n';
  return { stdout: listed.join(separator) + (listed.length ? separator : ''), stderr: diagnostics.join(''), exitCode: diagnostics.length ? 2 : listed.length ? 0 : 1 };
}


async function searchJson({ ctx, options, rawPatterns, fixed, globs, paths }) {
  let ignoreCase = false;
  for (const option of options) {
    if (option === '-i' || option === '--ignore-case') ignoreCase = true;
    else if (option === '-s' || option === '--case-sensitive') ignoreCase = false;
  }
  if (!rawPatterns.length) return { stdout: '', stderr: 'rg: no pattern given\n', exitCode: 2 };
  let regex;
  try {
    const patterns = rawPatterns.map(value => fixed ? value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') : value);
    regex = RE2JS.compile(patterns.length === 1 ? patterns[0] : patterns.map(value => `(?:${value})`).join('|'), ignoreCase ? RE2JS.CASE_INSENSITIVE : 0);
  } catch (error) { return { stdout: '', stderr: `rg: regex parse error: ${error.message}\n`, exitCode: 2 }; }
  // Line mode may omit LF from a class, but cannot satisfy an LF-only atom.
  // Inspect the pinned private compiler's rune instructions after normalization.
  if (regex.re2().prog.inst.some(inst => inst.constructor.isRuneOp(inst.op) &&
      inst.runes.length && inst.runes.every(rune => rune === 10))) {
    return { stdout: '', stderr: 'rg: the literal "\\n" is not allowed in a regex\n', exitCode: 2 };
  }
  validateRgGlobs(globs);
  // Explicit files are not filtered by glob / hidden / ignore; directories use ordered override and ignore precedence.
  const explicit = [], directories = [], inputDiagnostics = [];
  for (const path of paths) {
    try {
      if ((await ctx.fs.stat(ctx.fs.resolvePath(ctx.cwd, path))).isFile) explicit.push(path);
      else directories.push(path);
    } catch (error) {
      if (!isRgFilesystemError(error)) throw error;
      inputDiagnostics.push(rgDiagnostic(error));
    }
  }
  const selected = paths.length && !directories.length ? { stdout: '', stderr: '', exitCode: 0 }
    : await selectRgFiles(ctx, options, globs, directories.map(path => path.startsWith('-') ? ctx.fs.resolvePath(ctx.cwd, path) : path));
  // Invalid explicit roots must neither discard other roots nor fall back to cwd.
  if (inputDiagnostics.length) {
    selected.stderr = inputDiagnostics.join('') + selected.stderr;
    selected.exitCode = 2;
  }
  if (selected.exitCode === 1 && !paths.length) return { stdout: '', stderr: "rg: No files were searched, which means ripgrep probably applied a filter you didn't expect.\nRunning with --debug will show why files are being skipped.\n", exitCode: 2 };
  if (selected.exitCode === 1 && !explicit.length) return selected;
  // Selection errors retain already-selected files. A nonempty result with
  // an error remains exit 2; it must not look like a complete successful search.
  const records = [], diagnostics = selected.stderr ? [selected.stderr] : [];
  let outputBytes = 0, failed = selected.exitCode > 1;
  const rejectFile = (path, detail) => {
    failed = true;
    diagnostics.push(unsupported(detail, path).stderr);
  };
  const filePaths = [...explicit, ...selected.stdout.split('\0').filter(Boolean)];
  for (let fileIndex = 0; fileIndex < filePaths.length; fileIndex++) {
    const path = filePaths[fileIndex];
    let content;
    try {
      content = await ctx.fs.readFileBuffer(ctx.fs.resolvePath(ctx.cwd, path));
    } catch (error) {
      if (!isRgFilesystemError(error)) throw error;
      failed = true;
      diagnostics.push(rgDiagnostic(error));
      continue;
    }
    // IFileSystem's public return type is Uint8Array; it uses the same backing store and no longer copies the whole file.
    let bytes = Buffer.from(content.buffer, content.byteOffset, content.byteLength);
    // rg's UTF-8 BOM detection only removes the first BOM at the start of the file; JSON coordinates are counted in decoded bytes.
    if (bytes.length >= 3 && bytes[0] === 0xef && bytes[1] === 0xbb && bytes[2] === 0xbf) bytes = bytes.subarray(3);
    if (!options.includes('--text') && !options.includes('-a') && bytes.includes(0)) {
      if (fileIndex < explicit.length) rejectFile(path, 'Searches binary files by default; use --text explicitly');
      continue;
    }
    // The public API only validates encoding and does not allocate a whole-file temporary UTF-16 string for validation.
    if (!isUtf8(bytes)) { rejectFile(path, 'JSON text search in non-UTF-8 files'); continue; }
    let displayPath = path;
    for (const literal of paths.filter(value => value.startsWith('-'))) {
      const absolute = ctx.fs.resolvePath(ctx.cwd, literal);
      if (path === absolute || path.startsWith(absolute + '/')) { displayPath = literal + path.slice(absolute.length); break; }
    }
    // Rejecting a file discards only that file's rows and output charge.
    // Other readable files remain useful as an explicitly incomplete search.
    const recordStart = records.length, bytesStart = outputBytes;
    for (let start = 0, number = 1; start < bytes.length; number++) {
      const newline = bytes.indexOf(10, start), end = newline < 0 ? bytes.length : newline;
      if (end - start > maxJsonLineBytes) {
        records.length = recordStart; outputBytes = bytesStart;
        rejectFile(path, `JSON search line exceeding ${maxJsonLineBytes} bytes (line ${number} is ${end - start} bytes; LF not included, CR included, initial UTF-8 BOM in file not counted)`);
        break;
      }
      const line = bytes.subarray(start, end), matcher = regex.matcher(Array.from(line)), submatches = [];
      let matched = false, nonemptyEnd = -1;
      while (matcher.find()) {
        matched = true;
        const from = matcher.start(), to = matcher.end();
        // Rust regex does not report an empty match immediately after a non-empty match; rg JSON also does not list the EOF empty submatch.
        if (from === to && (from === nonemptyEnd || (newline < 0 && from === line.length))) continue;
        if (submatches.length >= ctx.limits.maxArrayElements) throw new Error('rg: matches per line exceed the interpreter limit');
        submatches.push({ match: { text: line.subarray(from, to).toString('utf8') }, start: from, end: to });
        if (from !== to) nonemptyEnd = to;
      }
      if (matched) {
        const record = JSON.stringify({ type: 'match', data: { path: { text: displayPath }, lines: { text: bytes.subarray(start, newline < 0 ? end : end + 1).toString('utf8') }, line_number: number, absolute_offset: start, submatches } });
        outputBytes += Buffer.byteLength(record) + 1;
        if (outputBytes > ctx.limits.maxOutputSize) throw new Error('rg: JSON output exceeds the interpreter limit');
        records.push(record);
      }
      start = end + 1;
    }
  }
  return { stdout: records.join('\n') + (records.length ? '\n' : ''), stderr: diagnostics.join(''), exitCode: failed ? 2 : records.length ? 0 : 1 };
}

export async function executeRg(args, ctx) {
  try { return await executeRgBody(args, ctx); }
  catch (error) { return { stdout: '', stderr: `rg: ${error.message}\n`, exitCode: 2 }; }
}
