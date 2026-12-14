export const guestInstallRequiredMessage = '"ERR_IOS_GUEST_INSTALL_REQUIRED: Please install the Linux environment in Settings first, then restart the on-device engine."';
export const guestSuspendedMessage = '"ERR_IOS_GUEST_SUSPENDED: The Linux environment did not end properly last time and has been suspended; re-enable it in Settings, then restart the on-device engine."';
// Owner-side metadata store only. No channel/native imports, filesystem probes,
// command execution, or guest boot. Publishing is a trusted bootstrap operation;
// it must never be exposed as a model/config/HTTP mutation API.
const unknown = Object.freeze({
  v: 1, source: 'none', state: 'unavailable', installed: 'unknown',
  available: false, enforcement: 'unknown', python: 'unknown',
  hint: '"You can connect to a computer to execute; the optional Linux environment must be installed by the App and confirmed available."',
});
const oneOf = (v, choices) => choices.includes(v);
export function createGuestMetadataStore() {
  let cached = unknown;
  return Object.freeze({
    read: () => cached,
    // A JSON transport value cannot invoke arbitrary property getters while
    // normalizing it. A malformed/new unsupported report replaces stale ready.
    publishJSON(text) {
      cached = unknown;
      if (typeof text !== 'string' || text.length > 4096) return false;
      let value;
      try { value = JSON.parse(text); } catch { return false; }
      if (!value || value.v !== 1 ||
          !oneOf(value.source, ['ios-native-owner', 'linux-test']) ||
          !oneOf(value.state, ['disabled', 'ready', 'busy', 'faulted', 'unavailable', 'suspended']) ||
          !oneOf(value.installed, ['present', 'absent', 'unknown']) ||
          typeof value.available !== 'boolean' ||
          !oneOf(value.enforcement, ['none', 'partial', 'strong', 'unknown']) ||
          !oneOf(value.python, ['supported', 'unsupported', 'unknown'])) return false;
      const suspended = value.suspended === true || value.state === 'suspended';
      const available = !suspended && value.available && value.installed === 'present' &&
        ['ready', 'busy'].includes(value.state);
      cached = Object.freeze({
        v: 1, source: value.source, state: suspended ? 'suspended' : value.state,
        installed: value.installed, available,
        suspended, suspendedReason: suspended ? 'crashed' : null,
        enforcement: value.enforcement === 'strong' ? 'unknown' : value.enforcement, python: value.python,
        // Test readiness is never presented as installed iSH capability.
        testOnly: value.source === 'linux-test',
        hint: value.source === 'linux-test' ? '"Linux test backend only; does not prove iSH or Apple capabilities."' : unknown.hint,
      });
      return true;
    },
    clear() { cached = unknown; },
  });
}
export function guestDescription(metadata) {
  if (metadata?.suspended || metadata?.state === 'suspended') return guestSuspendedMessage;
  if (!metadata || metadata.source === 'none') return '"The optional Linux execution environment is currently unavailable; install status is unknown."' + unknown.hint;
  if (metadata.testOnly) return '"Currently only the Linux test backend is connected; this does not mean iSH is installed or usable on the device."';
  if (!metadata.available) return '"The optional Linux execution environment is currently unavailable ("' + metadata.state + '")."' + unknown.hint;
  return '"Trusted native owner cached report: Linux execution environment available; constraint status is"' + metadata.enforcement + '". This query did not start or probe the environment."'
    + '"Ordinary shell scripts (including environment probing, pipes, script files, and bulk stdin) by default run entirely in Linux /bin/sh (Alpine ash); Bash-specific syntax is not guaranteed."'
    + '"If commands such as git, rg, or jq are missing, install them inside Linux; failure does not fall back to the virtual shell."'
    + '"Only node <script.js|script.cjs|script.mjs> scripts that are statically explicit and do not mix Linux or opaque execution still use the engine Node Worker; mixed scripts are rejected first and not executed."'
    + '"Dynamic commands or source/eval that do not select Node Worker all execute inside Linux; node there refers to the Linux program, not the engine Worker."'
    + '"The host maps only the workspace /workspace and the private temporary directory /tmp; full permissions will not expand these host mount scopes."';
}

// Apply transport/queue availability without booting or probing either one.
export function guestMetadataView(cached, hasTransport, queueState) {
  const store = createGuestMetadataStore();
  try { store.publishJSON(JSON.stringify(cached)); } catch {}
  const value = store.read();
  const state = value.suspended ? 'suspended' : !hasTransport ? 'unavailable' : ['faulted', 'closed'].includes(queueState) ? queueState : value.state;
  return Object.freeze({...value, state, available: value.available && hasTransport && !['faulted', 'closed'].includes(queueState)});
}
