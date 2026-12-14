// Node-stop Linux tests do not replace real OH NAPI lifecycle verification.
import hilog from '@ohos.hilog';
import common from '@ohos.app.ability.common';
import util from '@ohos.util';
import connection from '@ohos.net.connection';
import UIAbility from '@ohos.app.ability.UIAbility';
import preferences from '@ohos.data.preferences';
import type { HostState, HostEvent, HostOptions, HostLifecycleSnapshot } from 'libdsh_host.so';
import { loadNativeHost, peekNativeHost, nativeHostState, nativeHostTouched, configureNativeRecovery, NativeRecoveryGate } from './NativeHost';
import { RuntimeChannelError, RuntimeManifest, RuntimeFile, RuntimeInstaller, RuntimeLogs, RuntimeLogEntry,
  InstallProgress, validateEnvironment, validateStartOptions, resolveNativeLibraryDir,
  migrateLegacyProfilePatch, findThirdPartyBundles, disableThirdPartyBundlesInManifest } from './RuntimeCore';
import { OhosRuntimeStorage } from './OhosRuntimeStorage';
import { RuntimeRecovery } from './RuntimeRecovery';
import { OhosRecoveryStorage } from './OhosRecoveryStorage';
import { RuntimeLastKnownGood, LkgBoot } from './RuntimeLastKnownGood';
import { OhosLastKnownGoodStorage } from './OhosLastKnownGoodStorage';
import { RuntimePaths } from './RuntimePaths';
import { ManagedSkillService, ManagedSkillScope } from './ManagedSkillService';
import { PersistedRuntimeLog } from './PersistedRuntimeLog';
import { TransientTaskOwner } from './TransientTaskOwner';
import { RuntimeLifecycle, HostLifecycleAck } from './RuntimeLifecycle';
import { OhosLifecycleTransport } from './OhosLifecycleTransport';
import { LinuxControl, LinuxRunRequest } from './LinuxControl';
import type { LinuxProxyConfiguration } from './LinuxControl';
import { agentReminderAccess, backgroundComputePermission, backgroundComputeStatus } from './BackgroundCompute';

type RuntimeSink = (event: Map<string, Object | null>) => void;
const LIFECYCLE_NOTICE = 'Foreground and background states are not yet in sync; local tasks may still be paused or running; retrying.';
// Short of Android's two minutes: the system ending a suspended app is ordinary here,
// and a phone app is often only on screen for a moment. Long enough to outlast a start
// that crashes.
const HEALTHY_MS = 30000;

const PROGRESS_BYTES = 512 * 1024;

// Optional in-memory counts of existing calls, not CPU time or completed work.
class IdleDiagnosticsWindow {
  readonly id: string;
  readonly startedAtMs: number;
  stoppedAtMs: number | null = null;
  pollTicks: number = 0;
  collectCalls: number = 0;
  snapshotCalls: number = 0;
  emitStatusCalls: number = 0;
  lifecycleRefreshRequests: number = 0;
  manifestPairChecks: number = 0;

  constructor(id: string, startedAtMs: number) {
    this.id = id; this.startedAtMs = startedAtMs;
  }

  toMap(): Map<string, Object | null> {
    return new Map<string, Object | null>([
      ['id', this.id], ['startedAtMs', this.startedAtMs], ['stoppedAtMs', this.stoppedAtMs],
      ['counters', new Map<string, Object | null>([
        ['pollTicks', this.pollTicks], ['collectCalls', this.collectCalls],
        ['snapshotCalls', this.snapshotCalls], ['emitStatusCalls', this.emitStatusCalls],
        ['lifecycleRefreshRequests', this.lifecycleRefreshRequests], ['manifestPairChecks', this.manifestPairChecks]
      ])]
    ]);
  }
}

export class RuntimeController {
  private static shared: RuntimeController | null = null;
  private static foreground: boolean = false;
  private static ability: UIAbility | null = null;
  private static voiceCallAbilities: WeakSet<object> = new WeakSet<object>();
  readonly paths: RuntimePaths;
  readonly managedSkills: ManagedSkillService;
  private context: common.Context;
  private storage: OhosRuntimeStorage;
  private installer: RuntimeInstaller;
  private logs: RuntimeLogs = new RuntimeLogs();
  private persistedLogs: PersistedRuntimeLog;
  private lifecycle: RuntimeLifecycle;
  private taskOwner: TransientTaskOwner | null = null;
  private ownerlessIdle: HostLifecycleSnapshot | null = null;
  private retiredOwners: TransientTaskOwner[] = [];
  private ownerAbility: UIAbility | null = null;
  private lifecycleElapsedMs: number = 0;
  private idleDiagnosticsEnabled: boolean = false;
  private workspaceRecovery: boolean = false;
  private idleDiagnosticsWindow: IdleDiagnosticsWindow | null = null;
  private lastLifecycleError: string | null = null;
  private sinks: RuntimeSink[] = [];
  private initialized: Promise<void> | null = null;
  private manifest: RuntimeManifest | null = null;
  private installed: RuntimeManifest | null = null;
  private comparedManifest: RuntimeManifest | null = null;
  private comparedInstalled: RuntimeManifest | null = null;
  private comparedCurrent: boolean = false;
  private setupError: string | null = null;
  private lastError: string | null = null;
  private failureLines: string[] = [];
  private pending: string | null = null;
  private startCancelled: boolean = false;
  private startBegan: number = 0;
  private requestedStop: boolean = false;
  private stopping: Promise<void> | null = null;
  private linux: LinuxControl = new LinuxControl();
  private timer: number | null = null;
  private qualificationTimer: number | null = null;
  private pollIntervalMs: number = 100;
  private lastNative: HostState | null = null;
  private runtimeGeneration: number = 0;
  private recovery: RuntimeRecovery;
  private resetRequested: boolean = false;
  private attempt: string | null = null;
  private longTaskAllowed: boolean | null = null;
  private taskEnabled: boolean = false;
  private backgroundStore: preferences.Preferences | null = null;
  private backgroundLoaded: Promise<void> | null = null;
  private backgroundWrite: Promise<void> = Promise.resolve();
  private backgroundRevision: number = 0;
  private backgroundError: string | null = null;
  private runningSince: number | null = null;
  private markedHealthy: boolean = false;
  private runMode: string = 'normal';
  private lkgStorage: OhosLastKnownGoodStorage;
  private lastGood: RuntimeLastKnownGood;
  private bootProfile: LkgBoot | null = null;
  private pinnedProfile: boolean = false;
  private lkgPin: Promise<void> | null = null;
  private lkgRecovering: boolean = false;

  static get(context: common.Context): RuntimeController {
    if (RuntimeController.shared === null) RuntimeController.shared = new RuntimeController(context);
    return RuntimeController.shared;
  }

  static onForeground(ability: UIAbility): void {
    RuntimeController.ability = ability; RuntimeController.foreground = true;
    RuntimeController.shared?.abilityForeground(ability);
  }

  static onBackground(ability: UIAbility): void {
    if (RuntimeController.ability !== ability) return;
    RuntimeController.foreground = false;
    RuntimeController.shared?.taskOwner?.observe(false);
    RuntimeController.shared?.lifecycle.observe(false);
    RuntimeController.shared?.startPolling();
  }

  static onDestroy(ability: UIAbility): void {
    RuntimeController.voiceCallAbilities.delete(ability);
    if (RuntimeController.ability !== ability) return;
    RuntimeController.foreground = false; RuntimeController.ability = null;
    RuntimeController.shared?.retireOwner();
    RuntimeController.shared?.lifecycle.observe(false);
    RuntimeController.shared?.startPolling();
  }

  static setVoiceCallBackground(ability: object, active: boolean): void {
    if (active) RuntimeController.voiceCallAbilities.add(ability);
    else RuntimeController.voiceCallAbilities.delete(ability);
    if (RuntimeController.ability !== ability) return;
    RuntimeController.shared?.taskOwner?.setVoiceCallActive(active);
    RuntimeController.shared?.startPolling();
  }

  constructor(context: common.Context) {
    this.context = context;
    this.recovery = new RuntimeRecovery(new OhosRecoveryStorage(context), context.filesDir);
    this.lkgStorage = new OhosLastKnownGoodStorage(context);
    this.lastGood = new RuntimeLastKnownGood(this.lkgStorage);
    this.persistedLogs = PersistedRuntimeLog.get(context.filesDir);
    this.lifecycle = new RuntimeLifecycle(new OhosLifecycleTransport(),
      (): string => backgroundComputePermission(context.applicationInfo.accessTokenId),
      (): void => this.lifecycleChanged(),
      (ack: HostLifecycleAck): void => {
        this.ownerlessIdle = this.taskOwner === null && !ack.busy ? ack.nativeHost : null;
        this.taskOwner?.acknowledge(ack);
      });
    this.lifecycle.observe(RuntimeController.foreground);
    this.paths = new RuntimePaths(context.filesDir);
    this.runtimeGeneration = nativeHostState().consumed ? 1 : 0;
    this.managedSkills = new ManagedSkillService(this.paths.guestRoot, (scope: ManagedSkillScope): boolean => {
      const state = nativeHostState();
      return !this.requestedStop && this.pending === null && state.phase === 'running' &&
        scope.runtimeGeneration === this.runtimeGeneration && scope.token === state.token;
    });
    this.storage = new OhosRuntimeStorage(context.resourceManager, context.filesDir);
    this.installer = new RuntimeInstaller(this.storage, context.filesDir + '/dsh-runtime');
    const gate: NativeRecoveryGate = {
      prepare: (): Promise<void> => this.initialize(),
      check: (): void => this.checkRecovery(),
      begin: async (): Promise<string> => {
        const id = util.generateRandomUUID();
        await this.recovery.arm(id, Date.now(), 'nativeLoad');
        return id;
      },
      finish: (id: string, success: boolean): Promise<void> => this.recovery.finish(id, success, Date.now())
    };
    configureNativeRecovery(gate);
    this.startPolling();
  }

  private checkRecovery(): void {
    if (this.pending === 'restore' || this.lkgRecovering || this.lastGood.blocked()) throw new RuntimeChannelError('ohos_lkg_pending', 'Configuration recovery is not complete; starting the native engine was not allowed.');
    if (this.recovery.status().waitingInstall) throw new RuntimeChannelError('ohos_install_required', 'Runtime has been removed; install it explicitly before continuing.');
    if (this.resetRequested || this.recovery.status().resetPending) throw new RuntimeChannelError('ohos_restart_required', 'Reset is not complete yet. Reopen the app.');
  }

  private abilityForeground(ability: UIAbility): void {
    if (this.ownerAbility !== ability) this.bindOwner();
    this.taskOwner?.observe(true);
    this.lifecycle.observe(true);
    this.collect();
  }

  private bindOwner(): void {
    this.retireOwner();
    const host = peekNativeHost();
    if (host === null || RuntimeController.ability === null ||
        !['starting', 'running'].includes(host.getState().phase)) return;
    this.ownerAbility = RuntimeController.ability;
    this.taskOwner = new TransientTaskOwner(host, RuntimeController.foreground,
      (): void => this.lifecycle.observe(RuntimeController.foreground), RuntimeController.ability.context);
    this.taskOwner.setTaskEnabled(this.taskEnabled);
    this.taskOwner.setVoiceCallActive(RuntimeController.voiceCallAbilities.has(RuntimeController.ability));
  }

  private retireOwner(): void {
    this.ownerlessIdle = null;
    if (this.taskOwner !== null) {
      this.taskOwner.retire();
      if (this.taskOwner.cleanupPending()) this.retiredOwners.push(this.taskOwner);
    }
    this.taskOwner = null; this.ownerAbility = null;
  }

  phoneContext(ability: UIAbility | undefined): common.UIAbilityContext | null {
    if (ability === undefined || ability !== RuntimeController.ability || !RuntimeController.foreground ||
      this.requestedStop || this.pending !== null) return null;
    return ability.context;
  }

  private applyTaskEnabled(enabled: boolean): void {
    this.taskEnabled = enabled;
    this.taskOwner?.setTaskEnabled(enabled);
  }

  private loadBackgroundProtection(): Promise<void> {
    if (this.backgroundLoaded === null) {
      this.backgroundLoaded = (async (): Promise<void> => {
        const store = await preferences.getPreferences(this.context, { name: 'dsh-background-protection' });
        const enabled = await store.get('taskEnabled', false);
        this.backgroundStore = store;
        if (this.backgroundRevision === 0) this.applyTaskEnabled(enabled === true);
        this.backgroundError = null;
      })().catch((): void => {
        this.backgroundLoaded = null; this.backgroundStore = null;
        this.backgroundError = 'ohos_background_storage_failed';
        this.applyTaskEnabled(false);
      });
    }
    return this.backgroundLoaded;
  }

  async backgroundProtection(): Promise<Map<string, Object | null>> {
    await this.backgroundWrite;
    await this.loadBackgroundProtection();
    const status = backgroundComputeStatus(this.context.applicationInfo.accessTokenId);
    status.delete('computePermission');
    status.set('taskEnabled', this.taskEnabled);
    status.set('taskActive', this.taskOwner?.continuousActive() === true);
    status.set('cleanupPending', this.taskOwner?.cleanupPending() === true ||
      this.retiredOwners.some((owner: TransientTaskOwner): boolean => owner.cleanupPending()));
    const failure = this.backgroundError ?? this.taskOwner?.continuousError() ??
      this.retiredOwners.find((owner: TransientTaskOwner): boolean => owner.cleanupPending())?.continuousError() ?? null;
    if (failure !== null) {
      status.set('error', failure);
      status.set('actionRequired', failure === 'ohos_background_storage_failed' ? 'retry_saving_preference' : 'return_to_app_and_retry');
    }
    return status;
  }

  setBackgroundProtection(enabled: boolean): Promise<Map<string, Object | null>> {
    const revision = ++this.backgroundRevision;
    // Revocation closes native admission before any asynchronous storage work.
    if (!enabled) this.applyTaskEnabled(false);
    this.backgroundWrite = this.backgroundWrite.then(async (): Promise<void> => {
      await this.loadBackgroundProtection();
      const store = this.backgroundStore;
      if (store === null) return;
      try {
        await store.put('taskEnabled', enabled);
        await store.flush();
        if (revision === this.backgroundRevision) {
          this.backgroundError = null; this.applyTaskEnabled(enabled);
        }
      } catch (_) {
        if (revision === this.backgroundRevision) {
          this.backgroundError = 'ohos_background_storage_failed'; this.applyTaskEnabled(false);
        }
      }
    });
    return this.backgroundWrite.then((): Promise<Map<string, Object | null>> => this.backgroundProtection());
  }

  // This read and the toggle deliberately do not initialize, collect or emit.
  getIdleDiagnostics(): Map<string, Object | null> {
    return new Map<string, Object | null>([
      ['schema', 1], ['enabled', this.idleDiagnosticsEnabled], ['observedAtMs', Date.now()],
      ['window', this.idleDiagnosticsWindow?.toMap() ?? null]
    ]);
  }

  setIdleDiagnosticsEnabled(enabled: boolean): Map<string, Object | null> {
    if (enabled && !this.idleDiagnosticsEnabled) {
      this.idleDiagnosticsWindow = new IdleDiagnosticsWindow(util.generateRandomUUID(), Date.now());
      this.idleDiagnosticsEnabled = true;
    } else if (!enabled && this.idleDiagnosticsEnabled) {
      if (this.idleDiagnosticsWindow !== null) this.idleDiagnosticsWindow.stoppedAtMs = Date.now();
      this.idleDiagnosticsEnabled = false;
    }
    return this.getIdleDiagnostics();
  }

  initialize(): Promise<void> {
    if (this.initialized === null) this.initialized = this.prepareRecovery().catch((error: Error): void => {
      this.initialized = null;
      this.setupError = error instanceof RuntimeChannelError ? error.message : 'Startup recovery is incomplete; native library not loaded.';
      throw error;
    });
    return this.initialized;
  }

  private async prepareRecovery(): Promise<void> {
    await this.loadBackgroundProtection();
    if (this.resetRequested) throw new RuntimeChannelError('ohos_restart_required', 'Reset requested; please reopen the app and continue.');
    const recovering = this.recovery.status().resetPending;
    await this.readInstallation();
    this.workspaceRecovery = await this.storage.exists(this.workspaceRecoveryPath());
    await this.recovery.initialize(Date.now(), (): Promise<void> => this.installPayload(), nativeHostTouched);
    this.lkgRecovering = true;
    try { this.assertLkgStopped(); await this.lastGood.recoverPending(); }
    finally { this.lkgRecovering = false; }
    if (this.manifest !== null) {
      this.installed = await this.installer.installed();
      if (this.current() && !(await this.storage.exists(this.installer.base + '/installing.json'))) {
        this.setupError = null;
        if (recovering && !this.recovery.status().resetPending) this.lastError = null;
      }
    }
  }

  private async installPayload(): Promise<void> {
    if (this.manifest === null) throw new RuntimeChannelError('ohos_payload_missing', this.setupError ?? 'There is no runtime payload in HAP.');
    const manifest: RuntimeManifest = this.manifest;
    const began = Date.now();
    let step = '';
    let reported = -1;
    await this.storage.withBundledRuntime(async (): Promise<void> => {
      await this.installer.install(manifest, (progress: InstallProgress) => {
        if (progress.step !== step) {
          hilog.info(0x3F00, 'DshRuntime', 'install %{public}s at %{public}d ms', progress.step, Date.now() - began);
          step = progress.step;
        }
        // Dart draws one bar over unpacked bytes, as Android reports it: the per-file
        // check before it restarted the bar, and an event per file cost the phone minutes.
        if (progress.step !== 'extract') return;
        if (reported >= 0 && progress.done < progress.total && progress.done - reported < PROGRESS_BYTES) return;
        reported = progress.done;
        this.emit(new Map<string, Object | null>([
          ['type', 'progress'], ['step', progress.step], ['done', progress.done], ['total', progress.total]
        ]));
      });
    });
    hilog.info(0x3F00, 'DshRuntime', 'install finished in %{public}d ms', Date.now() - began);
  }

  private async readInstallation(): Promise<void> {
    try {
      this.manifest = await this.storage.readBundledManifest();
      this.installed = await this.installer.installed();
      if (await this.storage.exists(this.installer.base + '/installing.json')) this.setupError = 'Installation didn't finish during the last run; reinstall to continue.';
    } catch (error) {
      this.setupError = error instanceof RuntimeChannelError ? error.message : 'Unable to read the bundled runtime or installation record; please check the HAP runtime payload.';
    }
  }

  private current(): boolean {
    const manifest = this.manifest;
    const installed = this.installed;
    if (manifest === null || installed === null) {
      this.comparedManifest = null; this.comparedInstalled = null; this.comparedCurrent = false;
      return false;
    }
    // These private parsed records are read-only after acquisition. A successful
    // installed() re-read returns a new object, even when its version is unchanged.
    if (manifest === this.comparedManifest && installed === this.comparedInstalled) return this.comparedCurrent;
    if (this.idleDiagnosticsEnabled && this.idleDiagnosticsWindow !== null) this.idleDiagnosticsWindow.manifestPairChecks++;
    let matches = false;
    if (manifest.runtimeVersion === installed.runtimeVersion && manifest.dshVersion === installed.dshVersion &&
        manifest.nodeVersion === installed.nodeVersion && manifest.files.length === installed.files.length) {
      const files = new Map<string, RuntimeFile>();
      installed.files.forEach((file: RuntimeFile) => files.set(file.path, file));
      matches = manifest.files.every((file: RuntimeFile) => {
        const other = files.get(file.path);
        return other !== undefined && other.sha256 === file.sha256 && other.size === file.size;
      });
    }
    this.comparedManifest = manifest; this.comparedInstalled = installed; this.comparedCurrent = matches;
    return matches;
  }

  snapshot(): Map<string, Object | null> {
    if (this.idleDiagnosticsEnabled && this.idleDiagnosticsWindow !== null) this.idleDiagnosticsWindow.snapshotCalls++;
    const native = nativeHostState();
    this.syncManagedSkills(native);
    let phase = this.current() ? 'installed' : 'notInstalled';
    if (this.pending === 'install') phase = 'installing';
    else if (this.pending === 'start') phase = 'starting';
    else if (native.phase === 'starting' || native.phase === 'running' || native.phase === 'stopping') phase = native.phase;
    else if (native.phase === 'error' || (native.phase === 'exited' && !this.requestedStop)) phase = 'error';
    else if (this.lastError !== null || this.setupError !== null) phase = 'error';
    const recovery = this.recovery.status();
    if (recovery.failure !== null && phase === 'installed') phase = 'error';
    const recoveryFailure = recovery.failure === null ? null : new Map<string, Object | null>([
      ['kind', recovery.failure.kind], ['at', recovery.failure.at], ['exitCode', recovery.failure.exitCode],
      ['safeMode', recovery.failure.safeMode], ['summary', recovery.failure.summary], ['causeUnknown', true]
    ]);
    const active = native.phase === 'running';
    const failure = native.errorCode ?? (native.phase === 'exited' && !this.requestedStop ? 'ohos_node_exited' : null);
    return new Map<string, Object | null>([
      ['abi', 'arm64-v8a'], ['bundledVersion', this.manifest?.runtimeVersion ?? null],
      ['installedVersion', this.installed?.runtimeVersion ?? null], ['dshVersion', this.manifest?.dshVersion ?? null],
      ['nodeVersion', this.manifest?.nodeVersion ?? null], ['phase', phase],
      ['baseUrl', active ? native.baseUrl : null], ['token', active ? native.token : null],
      ['managedSkillGeneration', active ? this.managedSkills.generationFor(native.token) : null],
      ['error', this.lastError ?? this.setupError ?? native.errorMessage ??
        (native.phase === 'exited' && !this.requestedStop ? 'The local engine has exited; close and reopen the app before starting again.' :
          this.lifecycle.failureCode() !== null ? LIFECYCLE_NOTICE : null)],
      ['mode', native.consumed ? this.runMode : recovery.nextMode],
      ['safeState', recovery.nextMode === 'safe' ? 'on' : 'off'],
      ['safeReason', recovery.nextMode === 'safe' ? 'manual' : null], ['strikes', recovery.strikes], ['autoSafe', false],
      ['failure', recoveryFailure], ['mainFailure', null], ['healthyAt', null], ['networkBlocked', false], ['networkBlockedAt', null],
      ['workspaceRecovery', this.workspaceRecovery],
      ['directEngineEnabled', false], ['directEngineAvailable', false], ['directEngineActive', false],
      ['directEngineFallbackReason', null], ['currentExecutionMode', active ? 'ohos-embedded' : null],
      ['launchSelectedMode', native.consumed ? 'ohos-embedded' : null], ['launchSpawned', native.consumed],
      ['launchFailureReason', failure], ['resetPending', recovery.resetPending], ['waitingInstall', recovery.waitingInstall], ['tidyingFiles', false], ['lifecycle', this.lifecycle.status()],
      ['longTaskEligible', native.consumed && this.longTaskEligible()],
      ['transientTask', this.taskOwner?.status() ?? null],
      ['transientCleanup', this.retiredOwners.filter((owner: TransientTaskOwner): boolean => owner.cleanupPending())
        .map((owner: TransientTaskOwner): Map<string, Object | null> => owner.status())]
    ]);
  }

  // Eligibility only: whether the system accepts a task when asked is a later answer.
  // Asked once the engine has started; a remote-only app has no turn to keep going.
  private longTaskEligible(): boolean {
    if (this.longTaskAllowed === null) {
      this.longTaskAllowed = backgroundComputePermission(this.context.applicationInfo.accessTokenId) === 'granted';
    }
    return this.longTaskAllowed;
  }

  private lifecycleChanged(): void {
    const error = this.lifecycle.failureCode();
    if (error !== null && error !== this.lastLifecycleError) {
      this.logNote('lifecycle: ' + error);
      this.emit(new Map<string, Object | null>([['type', 'notice'], ['text', LIFECYCLE_NOTICE]]));
    }
    this.lastLifecycleError = error;
    this.emitStatus();
    if (this.canPausePolling()) this.collect();
    else if (!RuntimeController.foreground && this.timer === null) this.startPolling();
  }

  subscribe(sink: RuntimeSink): void {
    this.sinks.push(sink);
    this.initialize().then(() => {
      if (this.sinks.includes(sink)) sink(new Map<string, Object | null>([['type', 'status'], ['status', this.snapshot()]]));
    }).catch((): void => this.emitStatus());
  }

  unsubscribe(sink: RuntimeSink): void {
    this.sinks = this.sinks.filter((other: RuntimeSink) => other !== sink);
  }

  private emit(event: Map<string, Object | null>): void {
    this.sinks.forEach((sink: RuntimeSink): void => {
      try { sink(event); }
      catch (_) { /* Observer delivery must not alter runtime operation admission or completion. */ }
    });
  }

  private emitStatus(): void {
    if (this.idleDiagnosticsEnabled && this.idleDiagnosticsWindow !== null) this.idleDiagnosticsWindow.emitStatusCalls++;
    this.emit(new Map<string, Object | null>([['type', 'status'], ['status', this.snapshot()]]));
  }

  private canPausePolling(): boolean {
    if (RuntimeController.foreground || this.requestedStop || this.pending !== null || !this.lifecycle.synchronized() ||
        this.retiredOwners.some((owner: TransientTaskOwner): boolean => owner.cleanupPending())) return false;
    if (this.taskOwner !== null) return this.taskOwner.canPausePolling();
    // An Ability can be destroyed while the process remains alive. There is no
    // owner to grant CPU then; require a fresh idle ACK of that retired state.
    const acknowledged: HostLifecycleSnapshot | null = this.ownerlessIdle;
    if (acknowledged === null) return false;
    try {
      const current: HostLifecycleSnapshot | undefined = peekNativeHost()?.lifecycleSnapshot();
      return current !== undefined && current.engineGeneration === acknowledged.engineGeneration &&
        current.ownerGeneration === acknowledged.ownerGeneration && current.revision === acknowledged.revision &&
        current.available === 0 && current.clockFailed === 0 && current.foreground === 0 &&
        (current.phase === 0 || current.phase === 4);
    } catch (_) { return false; }
  }

  private scheduleQualification(): void {
    if (this.qualificationTimer !== null) clearTimeout(this.qualificationTimer);
    this.qualificationTimer = null;
    if (this.attempt === null || this.runningSince === null || this.runMode === 'safe') return;
    let due: number | null = this.markedHealthy ? null : this.runningSince + HEALTHY_MS;
    if (this.runMode === 'normal' && this.bootProfile !== null && !this.pinnedProfile) {
      const pinDue: number = this.runningSince + 120000;
      if (due === null || pinDue < due) due = pinDue;
    }
    if (due === null) return;
    this.qualificationTimer = setTimeout((): void => {
      this.qualificationTimer = null;
      // collect re-reads native state before either existing qualification.
      this.collect();
    }, Math.max(1, due - Date.now()));
  }

  private startPolling(state: HostState = nativeHostState()): void {
    const active: boolean = ['starting', 'running', 'stopping'].includes(state.phase);
    if (state.phase === 'running' && this.canPausePolling()) {
      if (this.timer !== null) clearInterval(this.timer);
      this.timer = null;
      this.scheduleQualification();
      return;
    }
    if (this.qualificationTimer !== null) clearTimeout(this.qualificationTimer);
    this.qualificationTimer = null;
    // Busy background work keeps its one-second owner heartbeat. Foreground,
    // startup and stop retain 100 ms; parked logs wait for the next collection.
    const interval: number = state.phase === 'running' && !RuntimeController.foreground && !this.requestedStop ? 1000 : 100;
    if (this.timer !== null && active && interval === this.pollIntervalMs) return;
    if (this.timer !== null) clearInterval(this.timer);
    this.timer = null;
    if (!active) return;
    this.pollIntervalMs = interval;
    this.timer = setInterval(() => {
      if (this.idleDiagnosticsEnabled && this.idleDiagnosticsWindow !== null) this.idleDiagnosticsWindow.pollTicks++;
      this.lifecycleElapsedMs += this.pollIntervalMs;
      this.collect();
    }, interval);
  }

  collect(): void {
    if (this.idleDiagnosticsEnabled && this.idleDiagnosticsWindow !== null) this.idleDiagnosticsWindow.collectCalls++;
    const state = nativeHostState();
    this.retiredOwners = this.retiredOwners.filter((owner: TransientTaskOwner): boolean => owner.cleanupPending());
    const finished = (state.phase === 'exited' || state.phase === 'error') && this.lastNative?.phase !== state.phase;
    this.lifecycle.runtime(state.phase === 'running' && !this.requestedStop ? state.baseUrl : null,
      state.phase === 'running' && !this.requestedStop ? state.token : null);
    if (finished) {
      this.retireOwner();
      const attempt = this.attempt;
      if (attempt !== null) {
        this.attempt = null;
        this.recovery.finish(attempt, this.requestedStop && state.phase === 'exited' && state.exitCode === 0,
          Date.now(), state.exitCode ?? 0, state.phase === 'error').then((): void => this.emitStatus()).catch((): void => {
            this.lastError = 'The exit recovery record was not confirmed persisted; next launch will conservatively report an abnormal exit.'; this.emitStatus();
          });
      }
    }
    this.noteHealthy(state);
    this.noteLastGood(state);
    if (this.lifecycleElapsedMs >= 1000) {
      this.lifecycleElapsedMs = 0;
      if (this.idleDiagnosticsEnabled && this.idleDiagnosticsWindow !== null) this.idleDiagnosticsWindow.lifecycleRefreshRequests++;
      this.lifecycle.refresh();
    }
    this.syncManagedSkills(state);
    if (state.token !== null) this.logs.rememberSecret(state.token);
    const batch: RuntimeLogEntry[] = [];
    const events: HostEvent[] = peekNativeHost()?.drainEvents() ?? [];
    for (const event of events) {
      if (event.kind === 'ready' && event.token !== undefined) this.logs.rememberSecret(event.token);
      if (event.kind === 'log' && event.line !== undefined && event.stream !== undefined) {
        batch.push(this.logs.append(event.line, event.stream));
      }
      if (event.kind === 'exit') batch.push(this.logs.append(`Node exited (code=${event.exitCode}); to start again, close and reopen the App.`, 'system'));
      if (event.kind === 'error') this.lastError = (event.errorCode ?? 'ohos_native_error') + ': ' + (event.message ?? 'The local engine encountered an error; please reopen the app.');
    }
    if (batch.length > 0) {
      this.persistedLogs.append(batch);
      this.emit(new Map<string, Object | null>([
        ['type', 'logs'], ['entries', batch.map((entry: RuntimeLogEntry) => entry.toMap())]
      ]));
    }
    if (finished) this.persistedLogs.flush().catch((): void => {
      console.warn('The runtime diagnostic log has not been fully persisted; check the persistence status in diagnostics.');
    });
    if (this.lastNative === null || state.phase !== this.lastNative.phase || state.exitCode !== this.lastNative.exitCode ||
        state.errorCode !== this.lastNative.errorCode || state.token !== this.lastNative.token) {
      if (state.phase === 'error' || (state.phase === 'exited' && !this.requestedStop)) this.failureLines = this.recentLogs(300);
      this.lastNative = state;
      this.emitStatus();
    }
    this.startPolling(state);
  }

  private noteHealthy(state: HostState): void {
    if (state.phase !== 'running' || this.attempt === null || this.markedHealthy || this.runMode === 'safe') return;
    const now = Date.now();
    if (this.runningSince === null) this.runningSince = now;
    if (now - this.runningSince < HEALTHY_MS) return;
    this.markedHealthy = true;
    // Unconfirmed, the run just stays counted as unclean: the safe side.
    this.recovery.markHealthy(this.attempt).then((): void => this.emitStatus()).catch((): void => {});
  }

  private noteLastGood(state: HostState): void {
    if (state.phase !== 'running' || this.requestedStop || this.attempt === null || this.runMode !== 'normal' ||
      this.pinnedProfile || this.bootProfile === null || this.runningSince === null || Date.now() - this.runningSince < 120000) return;
    this.pinnedProfile = true;
    // The running interval qualified this captured launch image. A later stop
    // does not substitute a newer disk configuration into this write.
    this.lkgPin = this.lastGood.pinBooted(this.bootProfile, Date.now()).catch((): void => {
      this.logNote('The last normal configuration has not been confirmed saved; this run can still continue.');
    });
  }

  reminderAccess(): string { return agentReminderAccess(this.context.applicationInfo.accessTokenId); }

  // For the log. Notices reach the person as they are, and these name the engine's
  // internals; what they need to know the app says itself, in their language.
  private logNote(text: string): void {
    const entry = this.logs.append(text, 'system');
    this.persistedLogs.append([entry]);
    this.emit(new Map<string, Object | null>([['type', 'logs'], ['entries', [entry.toMap()]]]));
  }

  private assertLkgStopped(): void {
    const state = nativeHostState();
    if ((nativeHostTouched() && peekNativeHost() === null) ||
      !((!state.consumed && state.phase === 'idle') || state.phase === 'exited' || state.phase === 'error')) {
      throw new RuntimeChannelError('ohos_lkg_engine_active', 'Stop the local engine and wait for it to actually exit before restoring the configuration.');
    }
  }

  async lastKnownGood(): Promise<Map<string, Object | null>> {
    if (this.pending !== null) throw new RuntimeChannelError('ohos_lkg_busy', 'Runtime operation not finished yet.');
    const initialized = this.initialized;
    if (initialized === null || this.lkgRecovering || this.lastGood.blocked() || this.resetRequested || this.recovery.status().resetPending) {
      throw new RuntimeChannelError('ohos_lkg_pending', 'Startup or config restore hasn't finished; no half-configured setup was previewed.');
    }
    this.pending = 'restore'; this.startPolling();
    try {
      // Read-only preview never initiates initialization or intent replay.
      await initialized;
      const state = nativeHostState();
      if (!(this.runMode === 'safe' && state.phase === 'running' && !this.requestedStop)) this.assertLkgStopped();
      await this.lkgPin;
      return await this.lastGood.preview();
    } finally { this.pending = null; this.startPolling(); }
  }

  async restoreLastKnownGood(): Promise<Map<string, Object | null>> {
    if (this.pending !== null) throw new RuntimeChannelError('ohos_lkg_busy', 'Runtime operation not finished yet.');
    if (this.resetRequested || this.recovery.status().resetPending) throw new RuntimeChannelError('ohos_restart_required', 'Reset is not complete yet. Reopen the app.');
    this.pending = 'restore'; this.startPolling();
    try {
      await this.initialize(); this.assertLkgStopped(); await this.lkgPin;
      const result = await this.lastGood.restore();
      this.logNote('Main configuration restored.');
      return result;
    } finally { this.pending = null; this.startPolling(); this.emitStatus(); }
  }

  async thirdPartyPlugins(): Promise<string[]> {
    const manifestPath = this.paths.dshHome + '/profiles/web/package.json';
    try {
      if (!await this.storage.exists(manifestPath)) return [];
      return findThirdPartyBundles(await this.storage.readText(manifestPath));
    } catch (_) {
      return [];
    }
  }

  async disableThirdPartyPlugins(): Promise<string[]> {
    if (this.pending !== null) throw new RuntimeChannelError('ohos_lkg_busy', 'Runtime operation not finished yet.');
    if (this.resetRequested || this.recovery.status().resetPending) {
      throw new RuntimeChannelError('ohos_restart_required', 'Reset is not complete yet. Reopen the app.');
    }
    this.pending = 'restore'; this.startPolling();
    try {
      await this.initialize(); this.assertLkgStopped(); await this.lkgPin;
      if (this.lkgRecovering || this.lastGood.blocked()) {
        throw new RuntimeChannelError('ohos_lkg_pending', 'Configuration restore is not complete; finish restoring first.');
      }
      await this.lkgStorage.assertUnlocked();
      const manifestPath = this.paths.dshHome + '/profiles/web/package.json';
      if (!await this.storage.exists(manifestPath)) return [];
      const result = disableThirdPartyBundlesInManifest(await this.storage.readText(manifestPath));
      if (!result.changed) return [];
      await this.storage.writeTextAtomic(manifestPath, result.text);
      this.logNote('[dsh-app] disabled third-party plugin(s) for recovery: ' + result.disabled.join(', '));
      return result.disabled;
    } finally { this.pending = null; this.startPolling(); this.emitStatus(); }
  }

  async install(dropKept: boolean): Promise<void> {
    if (dropKept) throw new RuntimeChannelError('ohos_unsupported', 'HarmonyOS does not yet support discarding staged retained items; complete recovery first.');
    if (this.pending !== null) throw new RuntimeChannelError('install_busy', 'The runtime is installing or starting.');
    if (nativeHostTouched()) throw new RuntimeChannelError('ohos_restart_required', 'This process has already tried to load the native library; reopen the app before installing.');
    this.pending = 'install'; this.lastError = null;
    this.emitStatus();
    try {
      await this.initialize();
      if (this.manifest === null) {
        this.initialized = this.readInstallation();
        await this.initialized;
      }
      if (this.manifest === null) throw new RuntimeChannelError('ohos_payload_missing', this.setupError ?? 'There is no runtime payload in HAP.');
      this.installed = null;
      if (this.recovery.status().waitingInstall) {
        await this.recovery.installPending((): Promise<void> => this.installPayload(), nativeHostTouched);
      } else {
        this.checkRecovery();
        await this.installPayload();
      }
      this.installed = await this.installer.installed();
      this.setupError = null;
    } catch (error) {
      if (this.recovery.status().resetPending) this.initialized = null;
      this.lastError = error instanceof RuntimeChannelError ? error.message : 'Runtime installation failed; the interruption record was kept; try installing again.';
      throw error as Error;
    } finally {
      this.pending = null; this.emitStatus();
    }
  }

  async start(env: Map<string, Object> | null, phoneStorage: boolean, mode: string | null, visualReplies: boolean): Promise<void> {
    validateStartOptions(phoneStorage, mode);
    const environment = validateEnvironment(env);
    const native = nativeHostState();
    if (this.pending === 'start') return;
    if (this.pending !== null) throw new RuntimeChannelError('start_busy', 'Runtime is installing.');
    this.pending = 'start'; this.startCancelled = false; this.lastError = null;
    this.startPolling();
    this.startBegan = Date.now();
    this.emitStatus();
    try {
      await this.initialize();
      this.traceStart('initialized');
      environment['DSH_APP_WORKSPACE_RECOVERY'] = this.workspaceRecovery ? '1' : '0';
      const selectedMode = await this.recovery.selectMode(mode);
      this.traceStart('mode ' + selectedMode);
      if ((native.phase === 'starting' || native.phase === 'running') && selectedMode === this.runMode) return;
      if (native.consumed) throw new RuntimeChannelError('ohos_restart_required', 'Startup mode saved; Node starts only once per App process. Please reopen the App.');
      this.installed = await this.installer.installed();
      this.traceStart('installation read');
      if (!this.current()) throw new RuntimeChannelError('ohos_install_required', 'The runtime isn't fully installed at the current version; install it first.');
      const nativeLibraryDir = resolveNativeLibraryDir(this.context.bundleCodeDir, this.context.applicationInfo.nativeLibraryPath);
      const dshHome = this.paths.dshHome;
      const workspace = this.paths.workspace;
      const cache = this.context.cacheDir + '/dsh-runtime';
      // The attachment store stops its own directory sync at HOME once Node starts.
      await this.storage.ensureDirectory(dshHome, true);
      await this.storage.ensureDirectory(this.paths.agentsHome);
      await this.storage.ensureDirectory(this.paths.outputs);
      await this.storage.ensureDirectory(this.paths.linuxDirectory);
      await new OhosRuntimeStorage(this.context.resourceManager, this.context.cacheDir).ensureDirectory(cache);
      await this.writeInstructions(dshHome, workspace, visualReplies);
      this.traceStart('directories ready');
      if (this.startCancelled) throw new RuntimeChannelError('ohos_start_cancelled', 'Startup canceled.');
      if (selectedMode === 'safe') {
        this.logNote('Safe mode uses a separate bundled config and won't overwrite the original web config; global patches and.env may still affect startup.');
      }
      Object.keys(environment).forEach((key: string) => this.logs.rememberSecret(environment[key]));
      const options: HostOptions = { runtimeRoot: this.installer.root, guestRoot: this.paths.guestRoot, dshHome: dshHome,
        workspaceRoots: [workspace], cacheDir: cache, nativeLibraryDir: nativeLibraryDir,
        linuxDirectory: this.paths.linuxDirectory, env: environment, safeMode: selectedMode === 'safe' };
      this.requestedStop = false;
      this.runtimeGeneration++;
      const host = await loadNativeHost();
      this.traceStart('native host loaded');
      this.bootProfile = null; this.pinnedProfile = false; this.runningSince = null; this.markedHealthy = false;
      if (selectedMode === 'normal') {
        await this.migrateProfilePatches(dshHome);
        try { this.bootProfile = await this.lastGood.captureBoot(); }
        catch (_) { this.logNote('A reliable recovery snapshot cannot be created for this startup configuration; normal startup will still continue.'); }
      }
      const attempt = util.generateRandomUUID();
      this.runMode = selectedMode;
      await this.recovery.arm(attempt, Date.now(), 'engineRun', selectedMode === 'safe');
      this.attempt = attempt;
      this.checkRecovery();
      if (this.startCancelled) throw new RuntimeChannelError('ohos_start_cancelled', 'Startup canceled.');
      host.start(options);
      this.traceStart('node started');
      this.bindOwner();
      this.startPolling();
    } catch (error) {
      if (this.attempt !== null && !nativeHostState().consumed) {
        const attempt = this.attempt; this.attempt = null;
        if (error instanceof RuntimeChannelError && (error.code === 'ohos_start_cancelled' || this.resetRequested)) await this.recovery.cancelBeforeStart(attempt);
        else await this.recovery.finish(attempt, false, Date.now(), 0, true);
      }
      if (!(error instanceof RuntimeChannelError && error.code === 'ohos_start_cancelled')) {
        this.lastError = error instanceof RuntimeChannelError ? error.message : 'The local engine failed to start; check the bundled native libraries and runtime.';
      }
      throw error as Error;
    } finally {
      this.pending = null; this.collect(); this.emitStatus();
    }
  }

  private async migrateProfilePatches(dshHome: string): Promise<void> {
    const targets: string[] = [dshHome + '/profiles/web/cordis.patch.yml', dshHome + '/cordis.patch.yml'];
    const removed: string[] = [];
    for (const target of targets) {
      try {
        if (!await this.storage.exists(target)) continue;
        const before = await this.storage.readText(target);
        const migrated = migrateLegacyProfilePatch(before);
        if (!migrated.changed) continue;
        await this.storage.writeTextAtomic(target, migrated.text);
        for (const key of migrated.removed) removed.push(key);
      } catch (_) {
        // Leave startup to KH Go rather than aborting if a patch file is unreadable or symlinked.
      }
    }
    if (removed.length > 0) {
      this.logNote('[dsh-app] migrated deprecated KH Go 0.3 config key(s): ' + removed.join(', '));
    }
  }

  private traceStart(step: string): void {
    hilog.info(0x3F00, 'DshRuntime', 'start %{public}s at %{public}d ms', step, Date.now() - this.startBegan);
  }

  // On next launch, switch to a separate rescue workspace index; only change it while the engine is stopped, and it takes effect only after the write is persisted.
  // The marker is placed in the runtime directory and cleared together with the runtime on reset, same as on Android.
  async setWorkspaceRecovery(enabled: boolean): Promise<void> {
    if (this.pending !== null || ['starting', 'running', 'stopping'].includes(nativeHostState().phase)) {
      throw new RuntimeChannelError('runtime_not_stopped', 'Engine has not stopped; workspace index was not switched.');
    }
    try {
      if (enabled) await this.storage.writeTextAtomic(this.workspaceRecoveryPath(), '1\n');
      else await this.storage.removeFile(this.workspaceRecoveryPath());
    } catch (_error) {
      throw new RuntimeChannelError('workspace_recovery_save_failed', 'Workspace index mode was not saved.');
    }
    this.workspaceRecovery = enabled;
    this.emitStatus();
  }

  private workspaceRecoveryPath(): string {
    return this.installer.base + '/workspace-recovery';
  }

  async reset(keep: string[], reinstall: boolean): Promise<void> {
    // A restore cut short that can't finish must not lock out the one way past it:
    // the committed reset drops it on reopening. Only a write in progress waits.
    if (this.pending === 'restore' || this.lkgRecovering) throw new RuntimeChannelError('ohos_lkg_pending', 'Config recovery is incomplete; reset not committed.');
    if (this.pending === 'install') throw new RuntimeChannelError('reset_busy', 'Installation in progress; reset was not submitted.');
    // Stop admission synchronously, including a loader currently awaiting I/O.
    this.resetRequested = true;
    await this.stop();
    await this.recovery.requestReset(keep, util.generateRandomUUID(), reinstall);
    try { this.emitStatus(); }
    finally {
      // Observer delivery cannot change the acknowledged durable transaction.
      throw new RuntimeChannelError('ohos_reset_committed', 'The reset request has been persisted; reopen the app to continue.');
    }
  }

  stop(): Promise<void> {
    if (this.pending === 'start') this.startCancelled = true;
    this.requestedStop = true;
    this.startPolling();
    this.managedSkills.stop(this.runtimeGeneration);
    if (this.stopping !== null) return this.stopping;
    this.stopping = this.finishStop().finally((): void => { this.stopping = null; });
    return this.stopping;
  }

  private async finishStop(): Promise<void> {
    const state = nativeHostState();
    if (['starting', 'running'].includes(state.phase)) {
      // Linux can only be enabled through the authenticated, ready Node endpoint.
      // Keep JS and its native join callbacks alive until that service retires.
      if (state.baseUrl !== null && state.token !== null) {
        try { await this.linux.shutdown(state.baseUrl, state.token); }
        catch (error) {
          this.lastError = 'Linux task or resource cleanup was not confirmed; stop operation incomplete. Check Linux status and retry.';
          this.emitStatus(); throw error as Error;
        }
      } else if (state.phase === 'running') {
        throw new RuntimeChannelError('ohos_linux_shutdown_unconfirmed', 'The running engine lacks a trusted control entry point; Node was not stopped.');
      }
      this.retireOwner();
      this.lifecycle.runtime(null, null);
      peekNativeHost()?.stop();
      this.startPolling();
      this.emitStatus();
    }
  }

  private linuxHost(): HostState {
    const state = nativeHostState();
    if (state.phase !== 'running' || state.baseUrl === null || state.token === null) {
      throw new RuntimeChannelError('ohos_linux_engine_unavailable', 'Please start the local engine first; a Linux status query will not start or install the engine.');
    }
    return state;
  }

  getLinuxStatus(): Promise<string> {
    const state = this.linuxHost();
    return this.linux.getStatus(state.baseUrl as string, state.token as string);
  }

  setLinuxEnabled(enabled: boolean): Promise<string> {
    if (this.requestedStop || this.resetRequested) throw new RuntimeChannelError('ohos_linux_stopping', 'The engine is stopping; the Linux switch was not changed.');
    const state = this.linuxHost();
    return this.linux.setEnabled(state.baseUrl as string, state.token as string, enabled);
  }

  setLinuxProxy(proxy: LinuxProxyConfiguration): Promise<string> {
    if (this.requestedStop || this.resetRequested) throw new RuntimeChannelError('ohos_linux_stopping', 'The engine is stopping; the Linux proxy was not changed.');
    const state = this.linuxHost();
    return this.linux.setProxy(state.baseUrl as string, state.token as string, proxy);
  }

  discardLinuxRetained(): Promise<string> {
    if (this.requestedStop || this.resetRequested) throw new RuntimeChannelError('ohos_linux_stopping', 'The engine is stopping; Linux data was not deleted.');
    const state = this.linuxHost();
    return this.linux.discardRetained(state.baseUrl as string, state.token as string);
  }

  runLinuxPrivateGuest(request: LinuxRunRequest): Promise<string> {
    if (this.requestedStop || this.resetRequested) throw new RuntimeChannelError('ohos_linux_stopping', 'The engine is stopping; the Linux job was not started.');
    const state = this.linuxHost();
    return this.linux.runPrivateGuest(state.baseUrl as string, state.token as string, request);
  }

  private syncManagedSkills(state: HostState): void {
    if (state.phase === 'running' && state.token !== null && !this.requestedStop && this.pending === null) {
      this.managedSkills.ready(this.runtimeGeneration, state.token);
    } else if (state.phase === 'stopping' || this.requestedStop) {
      this.managedSkills.stop(this.runtimeGeneration);
    } else if (state.phase === 'idle' || state.phase === 'exited' || state.phase === 'error') {
      this.managedSkills.retire();
    }
  }

  recentLogs(lines: number): string[] {
    return this.logs.snapshot(lines).entries.map((entry: RuntimeLogEntry) => entry.line);
  }

  logSnapshot(lines: number): Map<string, Object | null> {
    return this.logs.snapshot(lines).toMap();
  }

  failureLog(): string[] { return this.failureLines.slice(); }

  async clearFailure(): Promise<void> {
    await this.recovery.clearFailure();
    this.failureLines = []; this.lastError = null; this.emitStatus();
  }

  async publishDiagnostics(markdown: string): Promise<Map<string, Object | null> | null> {
    const bytes = markdown.length === 0 ? new Uint8Array(0) : new util.TextEncoder().encodeInto(markdown);
    if (!this.current() || bytes.byteLength > 256 * 1024) return null;
    const directory = this.paths.dshHome + '/dsh-app';
    await this.storage.ensureDirectory(directory);
    const path = directory + '/diagnostics.md';
    await this.storage.writeTextAtomic(path, markdown);
    return new Map<string, Object | null>([['path', path], ['bytes', bytes.byteLength]]);
  }

  async networkMetered(): Promise<boolean | null> {
    try {
      const network = await connection.getDefaultNet();
      if (network.netId === 0) return null;
      const caps = (await connection.getNetCapabilities(network)).networkCap;
      return caps === undefined ? null : !caps.includes(connection.NetCap.NET_CAPABILITY_NOT_METERED);
    } catch (_) { return null; }
  }

  private async writeInstructions(home: string, workspace: string, visual: boolean): Promise<void> {
    const path = home + '/AGENTS.md';
    const marker = '<!-- dsh-app:managed';
    if (await this.storage.exists(path) && !(await this.storage.readText(path)).startsWith(marker)) return;
    let text = `${marker} — After you delete this line, the KH Go App will no longer overwrite this file -->\n# Runtime environment (KH Go HarmonyOS edition)\n\n` +
      `- You are running in Node inside the HarmonyOS App process; the default workspace is \`${workspace}\`.\n` +
      `- Put files meant for the user in \`${this.paths.outputs}\`; the App's output list only shows files in this directory.\n` +
      '- Capabilities such as bash, rg, and git follow the engine's current capability list; there is no Android Ubuntu, PRoot, apt, or /sdcard mount.\n' +
      '- gh, python3, python, pip and pip3 in bash run in the App's built-in Linux environment and can see the current workspace; for other Linux programs use `linux <command>`. The user must first turn it on in Settings · Capabilities · Linux Environment; these commands return their output all at once when they finish, and only one runs at a time.\n' +
      '- For unsupported commands, explain the limitation and ask the user to run them on a connected computer; do not claim the command succeeded.\n' +
      '- Phone files are imported or exported through the app's system picker; other apps' data cannot be traversed.\n' +
      '- The app uses Flutter native UI; do not treat modifying the Harness web page as modifying the app UI.\n';
    if (visual) text += '\n## Visual replies (dsh-ui)\n\n' +
      '- This app can render the JSON inside ```dsh-ui fences as native cards. Use it only when clearer than text: comparing values, spotting trends or proportions, a few key numbers, comparing options, step progress, or asking the user to pick; not for chitchat, a single number, or plain lists.\n' +
      '- Format: write ```dsh-ui on the first line by itself, put JSON from the next line, and write ``` on the last line by itself. JSON written directly in the body cannot be rendered.\n' +
      '- Give the conclusion in one or two sentences first, then the cards; at most two per reply, and don't write the same data once as text, once as a table, and once as a chart.\n' +
      '- Put only one JSON object in the fence, no comments or trailing commas, no more than 4 KB (interaction card 8 KB). Data must be real; state estimates or examples in the caption.\n' +
      '- The root node uses stack; write type, title first (interactive cards also have v, data, calc), and children last: the card appears as you write.\n' +
      '- Common components: stack / row {children}; text {text}; metric {label, value, tone?: good|warn|bad, caption?}; chart {kind: bar|hbar|line|area|donut, categories, series: [{name?, values}], unit?, caption?} (values must match categories in length); compare {items: [{title, badge?, rows: [[name, value]]}]} (2–4 items); steps {items: [{label, status: done|current|todo|failed}]}; callout {text, tone?: info|good|warn|bad}; options {id, options: [{label, description?}], multi?, freetext?} (≤8 items); confirm {id, confirmLabel?, cancelLabel?}.\n' +
      '- Example:\n' +
      '```dsh-ui\n' +
      '{"type":"stack","title":"Spending over the last 4 months","children":[{"type":"metric","label":"Monthly average","value":"¥4,180"},{"type":"chart","kind":"bar","categories":["May","Jun","Jul","Aug"],"series":[{"values":[3800,4100,4520,4300]}],"unit":"yuan"}]}\n' +
      '```\n' +
      '- Put cards with options or confirm at the end of the reply, then end the turn; the user's choice comes back as a message starting with "[dsh-ui reply]". When asking just one simple question, use ask_user_question. Do not use cards to collect passwords, keys, or verification codes.\n' +
      '- To write an interactive card ("v":2, sliders, inputs, formulas), a quiz or form, a function plot, a timer / countdown / checklist, charts other than bar/hbar/line/area/donut, or a ```dsh-app single-file HTML mini app (games, animation simulations — the kind of thing dsh-ui can\'t do), first load the `dsh-go-visual` skill and follow it.\n';
    await this.storage.writeTextAtomic(path, text);
  }
}
