import { RuntimeChannelError } from './RuntimeCore';

// All paths come from Context.filesDir. The adapter must not follow links,
// overwrite an existing move target, or report a failed durable write as done.
export interface RecoveryStorage {
  read(path: string): Promise<string | null>;
  write(path: string, text: string): Promise<void>;
  kind(path: string): Promise<string>;
  mkdir(path: string): Promise<void>;
  move(from: string, to: string): Promise<void>;
  removeFile(path: string): Promise<void>;
  removeTree(path: string): Promise<void>;
}

export interface RecoveryFailure {
  kind: string;
  at: number;
  exitCode: number;
  safeMode: boolean;
  summary: string;
}
interface ActiveRun { id: string; at: number; phase: string; safeMode?: boolean; }
interface ModeRecord { schema: number; mode: string; }
interface BootRecord { schema: number; strikes: number; active: ActiveRun | null; failure: RecoveryFailure | null; }
interface ResetRecord { schema: number; id: string; keep: string[]; reinstall: boolean; stage: string; kept: string[]; restored: string[]; restorePending: string | null; }
export interface RecoveryStatus { nextMode: string; strikes: number; failure: RecoveryFailure | null; resetPending: boolean; waitingInstall: boolean; }

const UI_PATHS: string[] = ['root/.dsh/dsh-go', 'root/.dsh/skills', 'root/.agents/skills'];
const PLUGIN_PATHS: string[] = ['root/.dsh/profiles', 'root/.dsh/cordis.patch.yml', 'root/.dsh/.env'];
const STAGES: string[] = ['saving', 'deleting', 'waitingInstall', 'installing', 'restoring', 'complete'];
function fail(message: string): never { throw new RuntimeChannelError('ohos_recovery_invalid', message); }
function fresh(): BootRecord { return { schema: 1, strikes: 0, active: null, failure: null }; }
function validId(id: string): boolean { return typeof id === 'string' && /^[a-f0-9-]{36}$/.test(id); }
function keptPaths(keep: string[]): string[] {
  if (!Array.isArray(keep) || keep.length > 2 || keep.some((value: string) => value !== 'uiAndSkills' && value !== 'pluginsAndSettings') || new Set(keep).size !== keep.length) {
    fail('The restore retention option is invalid; no runtime data was deleted.');
  }
  return (keep.includes('uiAndSkills') ? UI_PATHS : []).concat(keep.includes('pluginsAndSettings') ? PLUGIN_PATHS : []);
}
function bootRecord(text: string | null): BootRecord {
  if (text === null) return fresh();
  const record = JSON.parse(text) as BootRecord;
  if (!record || record.schema !== 1 || !Number.isSafeInteger(record.strikes) || record.strikes < 0 || record.strikes > 2147483647 ||
    (record.active !== null && (!record.active || !validId(record.active.id) || !Number.isSafeInteger(record.active.at) || record.active.at < 0 || !['nativeLoad', 'engineRun'].includes(record.active.phase) ||
      (record.active.safeMode !== undefined && typeof record.active.safeMode !== 'boolean'))) ||
    (record.failure !== null && (!record.failure || !['killed', 'launchFailed'].includes(record.failure.kind) ||
      !Number.isSafeInteger(record.failure.at) || record.failure.at < 0 || !Number.isSafeInteger(record.failure.exitCode) || typeof record.failure.safeMode !== 'boolean' || typeof record.failure.summary !== 'string' || record.failure.summary.length > 500))) {
    fail('The startup recovery record is corrupted; explicitly reset the runtime environment; data was not cleared automatically.');
  }
  return record;
}
function resetRecord(text: string): ResetRecord {
  const record = JSON.parse(text) as ResetRecord;
  if (!record || record.schema !== 1 || !validId(record.id) || !STAGES.includes(record.stage) || typeof record.reinstall !== 'boolean' || (record.stage === 'waitingInstall' && record.reinstall)) fail('The reset transaction record is invalid; no deletion path was guessed.');
  const paths = keptPaths(record.keep);
  if (!Array.isArray(record.kept) || record.kept.length > paths.length || new Set(record.kept).size !== record.kept.length || record.kept.some((path: string) => !paths.includes(path))) {
    fail('The reset retention record is invalid; retained data was not deleted.');
  }
  if (!Array.isArray(record.restored) || new Set(record.restored).size !== record.restored.length || record.restored.some((path: string) => !record.kept.includes(path)) ||
    (record.restorePending !== null && (!record.kept.includes(record.restorePending) || record.restored.includes(record.restorePending))) ||
    (record.stage !== 'restoring' && record.restorePending !== null) ||
    (record.stage === 'complete' && record.restored.length !== record.kept.length) ||
    (['saving', 'deleting', 'waitingInstall', 'installing'].includes(record.stage) && record.restored.length !== 0)) fail('The retention item recovery receipt is invalid; the recovery step was not skipped.');
  return record;
}

// One instance per filesDir in the application process. initialize is idempotent;
// a later process alone interprets the persisted active run as an unclean exit.
export class RuntimeRecovery {
  readonly directory: string;
  readonly guestRoot: string;
  readonly payloadRoot: string;
  private storage: RecoveryStorage;
  private boot: BootRecord = fresh();
  private nextMode: string = 'normal';
  private pending: Promise<void> = Promise.resolve();
  private initialized: Promise<void> | null = null;
  private resetPending: boolean = false;
  private waitingInstall: boolean = false;

  constructor(storage: RecoveryStorage, filesDir: string) {
    if (!filesDir.startsWith('/') || filesDir === '/' || filesDir.endsWith('/') || filesDir.includes('\0') || filesDir.split('/').slice(1).some((part: string) => part === '' || part === '.' || part === '..')) fail('Invalid app file directory.');
    this.storage = storage;
    this.directory = filesDir + '/dsh-recovery';
    this.guestRoot = filesDir + '/runtime/rootfs';
    this.payloadRoot = filesDir + '/dsh-runtime';
  }

  private serial(work: () => Promise<void>): Promise<void> {
    const result = this.pending.then(work);
    this.pending = result.catch((): void => {});
    return result;
  }

  status(): RecoveryStatus {
    const failure = this.boot.failure;
    return { nextMode: this.nextMode, strikes: this.boot.strikes, resetPending: this.resetPending, waitingInstall: this.waitingInstall,
      failure: failure === null ? null : { kind: failure.kind, at: failure.at, exitCode: failure.exitCode,
        safeMode: failure.safeMode, summary: failure.summary } };
  }

  initialize(now: number, install: () => Promise<void>, nativeLoaded: () => boolean): Promise<void> {
    if (this.initialized === null) {
      this.initialized = this.serial(async (): Promise<void> => {
        await this.storage.mkdir(this.directory);
        const text = await this.storage.read(this.directory + '/reset.json');
        if (text !== null) {
          this.resetPending = true;
          if (nativeLoaded()) throw new RuntimeChannelError('ohos_restart_required', 'The runtime native library is already loaded; reopen the app to complete the reset.');
          await this.recoverReset(resetRecord(text), install, nativeLoaded);
          if (this.waitingInstall) { this.boot = fresh(); return; }
        }
        this.nextMode = this.readMode(await this.storage.read(this.directory + '/mode.json'));
        const boot = bootRecord(await this.storage.read(this.directory + '/boot.json'));
        if (boot.active !== null) {
          if (boot.active.safeMode !== true) boot.strikes = Math.min(2147483647, boot.strikes + 1);
          boot.failure = this.failure(boot.active.phase === 'nativeLoad' ? 'launchFailed' : 'killed', now, 0, boot.active.safeMode === true);
          boot.active = null;
          await this.storage.write(this.directory + '/boot.json', JSON.stringify(boot));
        }
        this.boot = boot;
      }).catch((error: Error): void => { this.initialized = null; throw error; });
    }
    return this.initialized;
  }

  private readMode(text: string | null): string {
    if (text === null) return 'normal';
    const record = JSON.parse(text) as ModeRecord;
    if (!record || record.schema !== 1 || !['normal', 'safe'].includes(record.mode)) fail('The startup mode record is corrupted; the startup configuration was not guessed.');
    return record.mode;
  }

  async selectMode(mode: string | null): Promise<string> {
    await this.serial(async (): Promise<void> => {
      if (this.initialized === null || this.resetPending) fail('Startup recovery has not finished yet.');
      if (mode !== null && mode !== 'normal' && mode !== 'safe') fail('Invalid startup mode.');
      const selected = mode ?? this.readMode(await this.storage.read(this.directory + '/mode.json'));
      if (mode !== null) {
        const record: ModeRecord = { schema: 1, mode: selected };
        // Do not acknowledge/reopen after an uncertain durable write. Repeating
        // an explicit request writes again, even if rename had already happened.
        await this.storage.write(this.directory + '/mode.json', JSON.stringify(record));
      }
      this.nextMode = selected;
    });
    return this.nextMode;
  }

  arm(id: string, at: number, phase: string = 'engineRun', safeMode: boolean = false): Promise<void> {
    return this.serial(async (): Promise<void> => {
      if (!validId(id) || !Number.isSafeInteger(at) || at < 0 || !['nativeLoad', 'engineRun'].includes(phase)) fail('Invalid startup identifier.');
      if (this.initialized === null || this.resetPending) fail('Startup recovery has not finished yet.');
      const boot = bootRecord(await this.storage.read(this.directory + '/boot.json'));
      if (boot.active !== null) fail('Startup marker already exists; cannot reuse the execution generation.');
      boot.active = { id, at, phase, safeMode };
      await this.storage.write(this.directory + '/boot.json', JSON.stringify(boot));
      this.boot = boot;
    });
  }

  finish(id: string, clean: boolean, at: number, exitCode: number = 0, launchFailed: boolean = false): Promise<void> {
    return this.serial(async (): Promise<void> => {
      const boot = bootRecord(await this.storage.read(this.directory + '/boot.json'));
      if (boot.active === null || boot.active.id !== id) return;
      if (!Number.isSafeInteger(at) || at < 0 || !Number.isSafeInteger(exitCode)) fail('Invalid exit record.');
      const nativeLoad = boot.active.phase === 'nativeLoad';
      const safeMode = boot.active.safeMode === true;
      boot.active = null;
      if (!clean || !nativeLoad) {
        if (!safeMode) boot.strikes = clean ? 0 : Math.min(2147483647, boot.strikes + 1);
        boot.failure = clean ? null : this.failure(launchFailed || nativeLoad ? 'launchFailed' : 'killed', at, exitCode, safeMode);
      }
      await this.storage.write(this.directory + '/boot.json', JSON.stringify(boot));
      this.boot = boot;
    });
  }

  // The current run got past starting up, so its end, whenever and however it comes,
  // doesn't say the next start will fail. Only short runs in a row add up.
  markHealthy(id: string): Promise<void> {
    return this.serial(async (): Promise<void> => {
      const boot = bootRecord(await this.storage.read(this.directory + '/boot.json'));
      if (boot.active === null || boot.active.id !== id || (boot.strikes === 0 && boot.failure === null)) return;
      boot.strikes = 0; boot.failure = null;
      await this.storage.write(this.directory + '/boot.json', JSON.stringify(boot));
      this.boot = boot;
    });
  }

  cancelBeforeStart(id: string): Promise<void> {
    return this.serial(async (): Promise<void> => {
      const boot = bootRecord(await this.storage.read(this.directory + '/boot.json'));
      if (boot.active === null || boot.active.id !== id) return;
      boot.active = null;
      await this.storage.write(this.directory + '/boot.json', JSON.stringify(boot));
      this.boot = boot;
    });
  }

  clearFailure(): Promise<void> {
    return this.serial(async (): Promise<void> => {
      const boot = bootRecord(await this.storage.read(this.directory + '/boot.json'));
      boot.failure = null;
      await this.storage.write(this.directory + '/boot.json', JSON.stringify(boot));
      this.boot = boot;
    });
  }

  requestReset(keep: string[], id: string, reinstall: boolean = false): Promise<void> {
    return this.serial(async (): Promise<void> => {
      keptPaths(keep);
      if (!validId(id) || typeof reinstall !== 'boolean') fail('The reset identifier or install selection is invalid.');
      await this.storage.mkdir(this.directory);
      const previous = await this.storage.read(this.directory + '/reset.json');
      if (previous !== null) {
        resetRecord(previous);
        throw new RuntimeChannelError('ohos_reset_pending', 'A reset request already exists; reopen the app to continue; the original kept selection was not overwritten.');
      }
      if (await this.storage.kind(this.directory + '/keep-' + id) !== 'missing') fail('The reset retention directory already exists; unknown data was not taken over.');
      const record: ResetRecord = { schema: 1, id, keep: keep.slice(), reinstall, stage: 'saving', kept: [], restored: [], restorePending: null };
      // A failed acknowledgement can follow a committed rename. Admission must
      // remain closed in this process even when the request reports an error.
      this.resetPending = true;
      try { await this.saveReset(record); }
      catch (_) {
        // The storage boundary may fail before or after rename/fsync. Neither
        // file existence nor an exception proves a durable commit outcome.
        throw new RuntimeChannelError('ohos_reset_commit_unknown', 'The persistent commit result of the reset request is unknown; the app was not automatically reopened.');
      }
    });
  }

  installPending(install: () => Promise<void>, nativeLoaded: () => boolean): Promise<void> {
    return this.serial(async (): Promise<void> => {
      const text = await this.storage.read(this.directory + '/reset.json');
      if (text === null) fail('There is no pending reset transaction for installation.');
      const record = resetRecord(text);
      if (record.stage !== 'waitingInstall') fail('Reset has not yet reached the waiting-for-install phase.');
      if (nativeLoaded()) throw new RuntimeChannelError('ohos_restart_required', 'The native library is already loaded; please reopen the app before installing.');
      this.resetPending = true;
      record.stage = 'installing';
      await this.saveReset(record);
      this.waitingInstall = false;
      await this.recoverReset(record, install, nativeLoaded);
      this.boot = bootRecord(await this.storage.read(this.directory + '/boot.json'));
    }).catch((error: Error): void => { if (this.resetPending) this.initialized = null; throw error; });
  }

  private failure(kind: string, at: number, exitCode: number, safeMode: boolean = false): RecoveryFailure {
    return { kind, at, exitCode, safeMode: safeMode,
      summary: kind === 'launchFailed' ? 'Local engine startup didn\'t finish.' : 'The engine did not confirm a clean exit last time; the exact reason is unknown.' };
  }

  private saveReset(record: ResetRecord): Promise<void> {
    return this.storage.write(this.directory + '/reset.json', JSON.stringify(record));
  }

  private async recoverReset(record: ResetRecord, install: () => Promise<void>, nativeLoaded: () => boolean): Promise<void> {
    const keepRoot = this.directory + '/keep-' + record.id;
    const assertUnloaded = (): void => {
      if (nativeLoaded()) throw new RuntimeChannelError('ohos_restart_required', 'The native library is already loaded; deletion or installation was not continued.');
    };
    assertUnloaded();
    if (record.stage === 'saving') {
      await this.storage.mkdir(keepRoot);
      for (const relative of keptPaths(record.keep)) {
        const from = this.guestRoot + '/' + relative;
        const to = keepRoot + '/' + relative;
        const sourceKind = await this.storage.kind(from);
        const targetKind = await this.storage.kind(to);
        if (sourceKind === 'symlink' || targetKind === 'symlink') fail('The retained item is a symbolic link; the target was not moved or deleted.');
        if (record.kept.includes(relative) && sourceKind === 'missing' && targetKind === 'missing') fail('A recorded retained item is missing; deleting the original data was not continued.');
        if (sourceKind !== 'missing' && targetKind !== 'missing') fail('The retained item exists on both ends; neither end was overwritten.');
        if (sourceKind !== 'missing') {
          await this.storage.mkdir(to.substring(0, to.lastIndexOf('/')));
          assertUnloaded();
          await this.storage.move(from, to);
        }
        if (sourceKind !== 'missing' || targetKind !== 'missing') {
          if (!record.kept.includes(relative)) record.kept.push(relative);
          await this.saveReset(record);
        }
      }
      record.stage = 'deleting'; await this.saveReset(record);
    }
    if (record.stage === 'deleting' || record.stage === 'waitingInstall' || record.stage === 'installing') {
      for (const relative of record.kept) {
        const kind = await this.storage.kind(keepRoot + '/' + relative);
        if (kind !== 'file' && kind !== 'directory') fail('The retained data can\'t be read; deletion or reinstall was not continued.');
      }
    }
    if (record.stage === 'deleting') {
      assertUnloaded(); await this.storage.removeTree(this.payloadRoot);
      assertUnloaded(); await this.storage.removeTree(this.guestRoot);
      // The last good config goes with the profile it describes, as Android's does
      // with its runtime directory. A restore cut short can't finish on what replaces it.
      for (const name of ['lkg-restore.json', 'lkg-restore-backup.json', 'lkg.json']) {
        await this.storage.removeFile(this.directory + '/' + name);
      }
      record.stage = record.reinstall ? 'installing' : 'waitingInstall'; await this.saveReset(record);
    }
    if (record.stage === 'waitingInstall') { this.waitingInstall = true; return; }
    if (record.stage === 'installing') {
      assertUnloaded(); await install();
      record.stage = 'restoring'; await this.saveReset(record);
    }
    if (record.stage === 'restoring') {
      for (const relative of record.kept) {
        const from = keepRoot + '/' + relative;
        const to = this.guestRoot + '/' + relative;
        const sourceKind = await this.storage.kind(from);
        const targetKind = await this.storage.kind(to);
        if (sourceKind === 'symlink' || targetKind === 'symlink') fail('The restore item is a symbolic link; target was not overwritten.');
        if (record.restored.includes(relative)) {
          if (sourceKind !== 'missing' || (targetKind !== 'file' && targetKind !== 'directory')) fail('The restored item does not match the receipt.');
          continue;
        }
        if (sourceKind !== 'missing' && targetKind !== 'missing') fail('The restore item exists on both sides; original data is retained pending handling.');
        if (sourceKind === 'missing') {
          if (targetKind === 'missing' || record.restorePending !== relative) fail('Reserved data or recovery intent is missing; an unknown target was not taken over.');
        } else {
          if (record.restorePending !== null && record.restorePending !== relative) fail('Another reserved item restoration has not been confirmed.');
          await this.storage.mkdir(to.substring(0, to.lastIndexOf('/')));
          record.restorePending = relative;
          await this.saveReset(record);
          assertUnloaded(); await this.storage.move(from, to);
        }
        record.restored.push(relative);
        record.restorePending = null;
        await this.saveReset(record);
      }
      record.stage = 'complete'; await this.saveReset(record);
    }
    // A persisted completion receipt does not replace checking the retained
    // bytes after reopening. Never clear pending after those bytes disappeared.
    for (const relative of record.restored) {
      const target = await this.storage.kind(this.guestRoot + '/' + relative);
      if ((target !== 'file' && target !== 'directory') || await this.storage.kind(keepRoot + '/' + relative) !== 'missing') {
        fail('Recovered retained items do not match the completion record; the reset flag was not cleared.');
      }
    }
    assertUnloaded();
    await this.storage.write(this.directory + '/boot.json', JSON.stringify(fresh()));
    const normal: ModeRecord = { schema: 1, mode: 'normal' };
    await this.storage.write(this.directory + '/mode.json', JSON.stringify(normal));
    this.nextMode = 'normal';
    await this.storage.removeTree(keepRoot);
    await this.storage.removeFile(this.directory + '/reset.json');
    this.resetPending = false;
    this.waitingInstall = false;
  }
}
