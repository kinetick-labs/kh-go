import { SandboxProvider } from '@deepseek-ai/dsh-sandbox';

// Keep the per-call policy and approval flow that dsh-bash-sandbox and tool-bash already have.
export default class OhSandboxProvider extends SandboxProvider {
  static inject = ['subprocess'];
  constructor(ctx) {
    if (process.platform !== 'openharmony' && globalThis[Symbol.for('dsh.go.ohos.sim')] !== true) throw new Error('The HarmonyOS sandbox backend can only be explicitly enabled by a HarmonyOS profile or the simulator');
    super(ctx);
  }
  async confine(argv, policy, signal) {
    return {
      argv: this.ctx.subprocess.prepare(argv, policy, signal),
      // ReadWriteFs uses path checks; it cannot defend against races where an external host swaps directories concurrently.
      enforcement: 'partial',
      denialSignatures: ['OHOS_SANDBOX_DENIED', 'EACCES', 'permission denied'],
      runnerFailureRules: [],
    };
  }
}
