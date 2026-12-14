import { randomUUID } from 'node:crypto';
import { guestMetadataView, guestInstallRequiredMessage, guestSuspendedMessage } from './metadata.mjs';
import { SerialGuestChannel } from './channel.mjs';
import { GuestPaths, guestEnvironment } from './paths.mjs';

export const guestUnavailableMessage = 'This command is unavailable natively on iOS; you can connect a computer to run it, or install the optional Linux environment and retry.';
const unsupported = 'ERR_IOS_GUEST_MIXED: This script mixes Node Worker with Linux commands or execution that cannot be safely determined; split it into separate tool calls. This script was not executed.';

export class GuestProvider {
  #channel;
  #queue;
  #forbiddenRoots;
  #readMetadata;
  #temporaryRoot;

  // channel is a trusted main-process native transport, never a model/config
  // supplied object. Merely creating this provider does not boot the guest.
  constructor({ channel, readMetadata, cleanupDeadline, temporaryRoot, forbiddenRoots = [] } = {}) {
    if (readMetadata !== undefined && typeof readMetadata !== 'function') throw new TypeError('Invalid trusted guest metadata reader');
    this.#readMetadata = readMetadata;
    this.#temporaryRoot = temporaryRoot;
    this.#channel = channel;
    this.#queue = channel && new SerialGuestChannel(channel, { cleanupDeadline });
    this.#forbiddenRoots = [...forbiddenRoots];
  }

  get metadata() {
    let cached;
    try { cached = this.#readMetadata?.(); } catch {}
    const value = guestMetadataView(cached, !!this.#queue, this.#queue?.state);
    return this.#channel?.suspended ? Object.freeze({ ...value, state: 'suspended',
      suspended: true, suspendedReason: 'crashed', available: false }) : value;
  }

  async execute({ decision, argv, policy, rootPermission, cwd, temporaryRoot, env, stdin, signal, graceMs, output }) {
    const fail = async (text, exitCode) => {
      await output('stderr', Buffer.from(text + '\n'));
      return { exitCode, signal: null };
    };
    if (decision.route === 'unsupported') return fail(unsupported, 2);
    const metadata = this.metadata;
    if (metadata.suspended) return fail(guestSuspendedMessage, 126);
    if (!this.#queue) return fail(guestUnavailableMessage, 127);
    if (this.#readMetadata) {
      if (metadata.installed !== 'present') return fail(metadata.installed === 'absent' ? guestInstallRequiredMessage :
        'ERR_IOS_GUEST_INSTALL_INVALID: The Linux installation state is incomplete; please reinstall the Linux environment in settings.', 127);
    }
    if (!Array.isArray(argv) || !['bash', 'sh'].includes(argv[0])
      || [...argv].some(value => typeof value !== 'string' || value.includes('\0'))) {
      return fail('ERR_IOS_GUEST_ROUTE: The Linux shell route only accepts a valid bash/sh argument array.', 2);
    }
    // Only the policy consumed from a one-use approved confinement ticket may
    // authorize native work. No direct spawn receives an inferred wider mode.
    if (!policy || !['read-only', 'workspace-write', 'danger-full-access'].includes(policy.mode)) {
      return fail('EACCES: IOS_GUEST_POLICY_REQUIRED: Linux execution requires a restricted ticket produced by existing sandbox approval.', 126);
    }
    // Full access cannot widen the native guest's workspace/temp mounts.
    const mode = policy.mode === 'read-only' ? 'read-only' : 'workspace-write';
    const paths = new GuestPaths({ workspaceRoot: policy.workspaceRoot, temporaryRoot: this.#temporaryRoot, forbiddenRoots: this.#forbiddenRoots });
    const guestCwd = paths.toGuest(cwd);
    if (guestCwd !== '/workspace' && !guestCwd.startsWith('/workspace/')) {
      return fail('ERR_IOS_GUEST_CWD: start from the workspace; if a temporary directory is needed, run cd /tmp inside the script.', 2);
    }
    const request = Object.freeze({
      id: randomUUID(),
      argv: Object.freeze(['/bin/sh', ...argv.slice(1)]),
      cwd: guestCwd, stdin,
      env: guestEnvironment(env, guestCwd),
      mode, rootWritable: rootPermission !== undefined,
      ...(rootPermission === undefined ? {} : { expectedRootDevice: rootPermission.expectedRootDevice, expectedRootInode: rootPermission.expectedRootInode }),
      mounts: Object.freeze(paths.mounts.map(row => Object.freeze({ ...row, readOnly: mode === 'read-only' }))),
    });
    return this.#queue.execute(request, { signal, graceMs, output });
  }

  dispose() { return this.#queue?.dispose() ?? Promise.resolve(); }
}
