/** Public failures contain no provider body, URL, credential, or causal stack. */
const MESSAGES = Object.freeze({
  approval_required: '"This charge was not approved; no generation request was submitted."',
  generation_failed: '"The server reported generation failure; the budget reservation is retained, and actual charges are subject to the bill."',
  recovery_unavailable: '"There is no known video task to continue checking; it was not resubmitted. Please check the original task and host media records."',
  budget_exceeded: '"Today’s media budget is used up (including reservations for unconfirmed charges); no request was submitted."',
  budget: '"The media budget ledger is unavailable or the reservation has crossed into another day; submission was not continued. Please check the host ledger."',
  submission_unknown: '"The submission result is unknown; the server may have started and charged. It will not retry automatically; the budget reservation is retained."',
  remote_may_continue: '"Local waiting has stopped; the server has not confirmed cancellation and may continue generating and charging; the budget reservation is retained."',
  invalid_request: '"Invalid generation parameters; please check the model and parameters."',
  not_configured: '"Please configure the image service first."',
  credential: '"The service key is unavailable; please check the credential settings on the host."',
  permission: '"The current session is not allowed to save images in this workspace."',
  unsupported_backend: '"The current file system does not support saving generated images."',
  unsafe_url: '"The service address or download address is not supported."',
  network: '"Unable to connect to the generation service; please try again later."',
  timeout: '"Generation timed out; please check the server status and try again."',
  cancelled: '"Generation canceled."',
  rate_limit: '"Too many service requests; please try again later."',
  authentication: '"Service authentication failed; please check the key and service address."',
  policy: '"The description or generated result did not pass content moderation."',
  provider: '"The generation service could not complete the request."',
  response: '"The generation service returned an unrecognized result."',
  too_large: '"The generated result exceeds the size limit."',
  storage: '"Host storage cannot reliably write media data; please check storage space, permissions, and file system support."',
  metadata: '"The generated result information exceeds the display limit."',
  cleanup_failed: '"Generation did not complete; some files could not be cleaned up. Please check host storage."',
});

export class MediaError extends Error {
  constructor(code) {
    const safeCode = Object.hasOwn(MESSAGES, code) ? code : 'provider';
    super(MESSAGES[safeCode]);
    this.name = 'MediaError';
    this.code = safeCode;
  }
}

export function fail(code) {
  throw new MediaError(code);
}

export function abortError(signal) {
  return new MediaError(signal?.reason instanceof MediaError
    ? signal.reason.code : signal?.reason?.name === 'TimeoutError' ? 'timeout' : 'cancelled');
}

export function checkAbort(signal) {
  if (signal?.aborted) throw abortError(signal);
}

export function safeFailure(error, signal) {
  if (error instanceof MediaError && error.code === 'cleanup_failed') return error;
  if (signal?.aborted) return abortError(signal);
  return error instanceof MediaError ? error : new MediaError('provider');
}
