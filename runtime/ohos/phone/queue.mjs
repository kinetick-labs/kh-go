import { createHash, randomUUID, timingSafeEqual } from 'node:crypto';
import { isDeepStrictEqual } from 'node:util';
import { validateJsonSchemaValue } from '@deepseek-ai/dsh-tools';
import { phoneResultSchema } from './catalog.mjs';

// Admission limits, not measured device capacity. The wire byte limit matches Android's MAX_LINE.
export const PHONE_WIRE_BYTES = 4 * 1024 * 1024;
export const PHONE_PENDING_LIMIT = 8;
const RECENT_LIMIT = 64;
const HANDOFF_MS = 600_000;
const ORDINARY_MS = 30_000;
const outcome = (status, code, message, dispatched = false) =>
  Object.freeze({ status, effect: 'none', evidence: 'unknown', dispatched, code, message });
const key = (engineId, generation) => JSON.stringify([engineId, generation]);
const sameScope = (a, b) => a.engineId === b.engineId && a.bridgeGeneration === b.bridgeGeneration;
const success = {
  mcp__phone__open: ['opened_ui', 'opened_ui'], mcp__phone__intent: ['opened_ui', 'opened_ui'],
  mcp__phone__notify: ['notification_published', 'unknown'], mcp__phone__clipboard: ['clipboard_written', 'unknown'],
  mcp__phone__handoff: ['none', 'user_confirmed'],
};

export class PhoneProtocolError extends Error {
  constructor(code, message, status = 409) { super(message); this.code = code; this.status = status; }
}
const fail = (code, message, status) => new PhoneProtocolError(code, message, status);

/** Owns pending promises only. Durable tool outcomes belong to the existing lifecycle journal. */
export class PhoneQueue {
  #pending = new Map();
  #recent = new Map();
  #calls = new Map();
  #listeners = new Set();
  #timer;
  #scope;
  #lastNow = -1;
  #closed = false;
  constructor(native) { this.native = native; }

  #finish(row, result, submitted) {
    if (!this.#pending.delete(row.request.requestId)) return;
    row.signal.removeEventListener('abort', row.abort);
    // Terminal cache retains no model arguments or resolver/listener closures.
    const receipt = { request: { engineId: row.request.engineId, bridgeGeneration: row.request.bridgeGeneration,
      requestId: row.request.requestId }, nonce: row.nonce, callKey: row.callKey, result, submitted };
    this.#recent.set(row.request.requestId, receipt);
    while (this.#recent.size > RECENT_LIMIT) {
      const first = this.#recent.keys().next().value;
      this.#calls.delete(this.#recent.get(first).callKey); this.#recent.delete(first);
    }
    row.resolve(result);
    if (!this.#pending.size) { clearTimeout(this.#timer); this.#timer = undefined; }
    this.#notify();
  }

  #stop(row, status, code, message) {
    let started = false;
    if (row.nonce) {
      try { started = this.native.revoke({ ...row.request, executionNonce: row.nonce }); }
      catch { started = null; }
    }
    const uncertain = started !== false && row.request.tool !== 'mcp__phone__handoff';
    this.#finish(row, outcome(uncertain ? 'unknown' : status, code,
      uncertain ? `${message} The action may already have been dispatched, and the outcome is unknown; it will not be retried automatically.` : message, started !== false));
  }

  #notify() {
    for (const listener of [...this.#listeners]) {
      try { listener(); }
      catch { process.emitWarning('A phone callback subscriber failed', { code: 'OHOS_PHONE_LISTENER' }); }
    }
  }

  #sync() {
    let state;
    try { state = this.native.snapshot(); } catch { state = null; }
    if (!state?.available || typeof state.engineId !== 'string' || !state.engineId ||
        !Number.isSafeInteger(state.bridgeGeneration) || state.bridgeGeneration <= 0 ||
        !Number.isSafeInteger(state.nowMs) || state.nowMs < 0 ||
        (this.#scope === key(state.engineId, state.bridgeGeneration) && state.nowMs < this.#lastNow)) {
      for (const row of [...this.#pending.values()]) this.#stop(row, 'failed', 'native_unavailable', 'Local phone callback or continuous timing is unavailable.');
      // Off screen the app has no owner attached, and that is the reason worth giving.
      if (state?.foreground === false) throw fail('not_foreground', 'KH Go is not in the foreground; cannot perform phone actions.');
      throw fail('native_unavailable', 'Local phone callback or continuous timing is unavailable.', 503);
    }
    const scope = key(state.engineId, state.bridgeGeneration);
    if (this.#scope !== scope) {
      for (const row of [...this.#pending.values()]) this.#stop(row, 'failed', 'owner_retired', 'This phone callback has been retired.');
      this.#scope = scope;
    }
    this.#lastNow = state.nowMs;
    for (const row of [...this.#pending.values()]) {
      if (state.nowMs >= row.request.deadlineMs) this.#stop(row, 'timed_out', 'deadline_expired', 'Phone action timed out while waiting.');
      else if (!state.foreground && !row.nonce) this.#stop(row, 'failed', 'not_foreground', 'KH Go is no longer in the foreground; this action was not dispatched.');
    }
    return state;
  }

  #arm() {
    if (this.#timer !== undefined || !this.#pending.size) return;
    const next = Math.min(1000, ...[...this.#pending.values()].map(row => Math.max(1, row.request.deadlineMs - this.#lastNow)));
    this.#timer = setTimeout(() => {
      this.#timer = undefined;
      try { this.#sync(); } catch { /* #sync has settled pending calls with an explicit failure. */ }
      this.#arm();
    }, next);
  }

  #authorize(auth, foreground) {
    if (this.#closed) throw fail('closed', 'Phone callback closed.', 410);
    const state = this.#sync();
    if (!auth || !sameScope(auth, state) || typeof auth.owner !== 'string' || !/^[a-f0-9]{64}$/.test(auth.owner) ||
        typeof state.ownerHash !== 'string' || !/^[a-f0-9]{64}$/.test(state.ownerHash) ||
        !timingSafeEqual(createHash('sha256').update(auth.owner).digest(), Buffer.from(state.ownerHash, 'hex'))) {
      throw fail('wrong_owner', 'Invalid phone callback identity.', 403);
    }
    if (foreground && !state.foreground) throw fail('not_foreground', 'Please return to KH Go in the foreground before operating.');
    return state;
  }

  enqueue({ sessionId, callId, tool, args, signal }) {
    if (this.#closed) throw fail('closed', 'Phone callback closed.', 410);
    const state = this.#sync();
    if (!state.foreground) throw fail('not_foreground', 'KH Go is not in the foreground; cannot perform phone actions.');
    if (signal.aborted) return Promise.resolve(outcome('cancelled', 'cancelled', 'Phone action canceled; not dispatched.'));
    const callKey = JSON.stringify([sessionId, callId]);
    if (this.#calls.has(callKey)) throw fail('duplicate_call', 'The same tool call cannot be dispatched again.');
    if (this.#pending.size >= PHONE_PENDING_LIMIT) throw fail('busy', 'Too many pending phone operations; wait for the current operation to finish.');
    const timeoutMs = tool === 'mcp__phone__handoff' ? HANDOFF_MS : ORDINARY_MS;
    const request = { v: 1, engineId: state.engineId, bridgeGeneration: state.bridgeGeneration,
      requestId: randomUUID(), sessionId, callId, tool, args, timeoutMs, deadlineMs: state.nowMs + timeoutMs };
    if (Buffer.byteLength(JSON.stringify(request)) > PHONE_WIRE_BYTES - 1024) throw fail('too_large', 'Phone request exceeds the 4 MiB transfer limit.', 413);
    const pending = Promise.withResolvers();
    const row = { request, callKey, signal, resolve: pending.resolve, phase: 'queued', nonce: null };
    row.abort = () => this.#stop(row, 'cancelled', 'cancelled', 'Phone operation canceled.');
    signal.addEventListener('abort', row.abort, { once: true });
    this.#calls.set(callKey, request.requestId); this.#pending.set(request.requestId, row);
    this.#arm(); this.#notify();
    return pending.promise;
  }

  /** Whether a call could start now: when it can't, asking first only wastes the answer. */
  canRun() {
    if (this.#closed) return false;
    try { const state = this.native.snapshot(); return state?.available === true && state.foreground === true; }
    catch { return false; }
  }

  next(auth) {
    this.#authorize(auth, true);
    const row = [...this.#pending.values()].find(value => value.phase === 'queued');
    return row ? structuredClone(row.request) : null;
  }

  claim(auth, requestId) {
    this.#authorize(auth, true);
    const row = this.#pending.get(requestId);
    if (!row || row.phase !== 'queued') throw fail('not_pending', 'The request has been claimed, ended, or does not exist.', 410);
    const executionNonce = randomUUID();
    // Synchronous native registration repeats foreground/generation/deadline checks.
    if (this.native.claim({ ...row.request, executionNonce }) !== true) throw fail('native_busy', 'The previous native phone operation has not exited yet.');
    row.nonce = executionNonce; row.phase = 'claimed';
    this.#notify();
    return { request: structuredClone(row.request), executionNonce };
  }

  waiting(auth, requestId, executionNonce) {
    this.#authorize(auth, false);
    const row = this.#pending.get(requestId);
    if (!row || !row.nonce || row.nonce !== executionNonce || row.request.tool !== 'mcp__phone__handoff') throw fail('stale', 'Handback prompt expired.', 410);
    row.phase = 'waiting_user'; this.#notify();
    return { accepted: true, phase: row.phase };
  }

  result(auth, requestId, executionNonce, result) {
    const state = this.#authorize(auth, false);
    const old = this.#recent.get(requestId);
    if (old) {
      if (old.nonce !== executionNonce || !sameScope(old.request, auth)) throw fail('stale', 'The phone receipt identity is no longer valid.', 410);
      if (old.submitted && !isDeepStrictEqual(old.submitted, result)) throw fail('conflicting_result', 'The same request cannot report different results.');
      return { accepted: old.submitted !== undefined, result: structuredClone(old.result) };
    }
    const row = this.#pending.get(requestId);
    if (!row || !row.nonce || row.nonce !== executionNonce) throw fail('stale', 'The phone receipt identity is no longer valid.', 410);
    const expected = result?.effect === 'reminder_scheduled' && row.request.tool === 'mcp__phone__intent' &&
      ['alarm', 'timer'].includes(row.request.args.kind) ? ['reminder_scheduled', 'unknown'] : success[row.request.tool];
    if (validateJsonSchemaValue(phoneResultSchema, result).length || !/^[a-z][a-z0-9_]{0,63}$/.test(result.code) ||
        Buffer.byteLength(result.message) > 8192 ||
        (result.status === 'succeeded' && (!result.dispatched ||
          result.effect !== expected?.[0] || result.evidence !== expected?.[1])) ||
        (result.status !== 'succeeded' && (result.effect !== 'none' || result.evidence !== 'unknown'))) {
      throw fail('bad_result', 'The phone receipt format or result evidence is invalid.', 400);
    }
    if (row.request.tool === 'mcp__phone__handoff' && result.evidence === 'user_confirmed' && !state.foreground) {
      throw fail('not_foreground', 'Return to KH Go in the foreground before tapping Continue.');
    }
    // Native rejects a success before dispatch and keeps a still-running system action occupied.
    if (this.native.complete({ ...row.request, executionNonce, result }) !== true) throw fail('not_completed', 'The native phone action has not been confirmed as finished.');
    const value = structuredClone(result);
    this.#finish(row, value, structuredClone(value));
    return { accepted: true, result: structuredClone(value) };
  }

  cancel(auth, requestId) {
    this.#authorize(auth, false);
    const row = this.#pending.get(requestId);
    if (row) this.#stop(row, 'cancelled', 'user_stopped', 'The user stopped this phone operation.');
    return { accepted: row !== undefined };
  }

  subscribe(listener) { this.#listeners.add(listener); return () => this.#listeners.delete(listener); }
  status() { return { pending: this.#pending.size, recent: this.#recent.size, listeners: this.#listeners.size, timer: this.#timer !== undefined }; }
  close() {
    if (this.#closed) return;
    this.#closed = true;
    for (const row of [...this.#pending.values()]) this.#stop(row, 'cancelled', 'closed', 'The engine phone callback is closed.');
    clearTimeout(this.#timer); this.#timer = undefined; this.#listeners.clear(); this.#recent.clear(); this.#calls.clear();
  }
}
