// A single same-origin document. The Worker hashes this exact script string
// for CSP; no template interpolates submission data or the administrator key.
export const WORKSHOP_ADMIN_SCRIPT = String.raw`
'use strict';
/* WORKSHOP_ADMIN_LOGIC_START */
const adminLogic = (() => {
  const base = '/api/workshop/v1/admin';
  const statuses = ['draft', 'pending', 'approved', 'rejected', 'withdrawn'];
  const kinds = ['pet', 'companion', 'theme'];
  const media = ['image/png', 'image/jpeg', 'image/webp'];
  const fail = (code) => { throw { code: code || 'console_bad_response', unknown: false }; };
  const sid = (value) => typeof value === 'string' && /^[a-f0-9]{32}$/.test(value);
  const object = (value) => value !== null && typeof value === 'object' && !Array.isArray(value);
  const reasonValid = (value) => typeof value === 'string' && !/^[\s\u0085]*$/u.test(value) &&
    Array.from(value).length <= 2000 && !/[\u0000-\u001f\ud800-\udfff]/u.test(value);
  const plain = (value) => value === null || value === undefined ? '—' : String(value);
  const text = (node, value) => { node.textContent = plain(value); return node; };
  const jsonText = (value) => JSON.stringify(value, null, 2);
  function checkedId(value) { if (!sid(value)) fail('console_invalid_target'); return value; }
  function index(value) {
    const number = typeof value === 'string' && /^(0|[1-9][0-9]*)$/.test(value) ? Number(value) : value;
    if (!Number.isSafeInteger(number) || number < 0) fail('console_invalid_target');
    return String(number);
  }
  function query(values) {
    const pairs = Object.entries(values).filter(([, value]) => value !== null && value !== undefined && value !== '');
    return pairs.length ? '?' + pairs.map(([key, value]) => encodeURIComponent(key) + '=' + encodeURIComponent(String(value))).join('&') : '';
  }
  function request(operation, params, key) {
    if (typeof key !== 'string' || key.length < 32 || key.length > 4096) fail('console_invalid_key');
    const p = params || {};
    let path, body;
    if (operation === 'submissions' || operation === 'reports') {
      if (p.kind && !kinds.includes(p.kind)) fail('console_invalid_filter');
      const allowed = operation === 'submissions' ? statuses : ['open', 'resolved'];
      if (p.status && !allowed.includes(p.status)) fail('console_invalid_filter');
      if (p.cursor !== null && p.cursor !== undefined && !sid(p.cursor)) fail('console_invalid_cursor');
      path = '/' + operation + query({ status: p.status, kind: p.kind, limit: 20, cursor: p.cursor });
    } else if (operation === 'submission') {
      path = '/submissions/' + checkedId(p.id) + query({ filesLimit: 50,
        filesCursor: p.filesCursor === null || p.filesCursor === undefined ? null : index(p.filesCursor) });
    } else if (operation === 'preview') {
      path = '/submissions/' + checkedId(p.id) + '/preview' + query({ file: index(p.file) });
    } else if (operation === 'publicPreview') {
      path = '/submissions/' + checkedId(p.id) + '/public-preview';
    } else if (operation === 'report') {
      path = '/reports/' + checkedId(p.id);
    } else if (operation === 'audit') {
      if (p.cursor !== null && p.cursor !== undefined && !sid(p.cursor)) fail('console_invalid_cursor');
      path = '/audit' + query({ limit: 20, cursor: p.cursor });
    } else {
      if (!reasonValid(p.reason)) fail('console_bad_reason');
      if (operation === 'review') {
        if (!['approve', 'reject'].includes(p.decision)) fail('console_invalid_action');
        path = '/submissions/' + checkedId(p.id) + '/review';
        body = { decision: p.decision, reason: p.reason };
      } else if (operation === 'withdraw') {
        path = '/submissions/' + checkedId(p.id) + '/withdraw'; body = { reason: p.reason };
      } else if (operation === 'resolve') {
        if (!['handled', 'dismissed'].includes(p.decision)) fail('console_invalid_action');
        path = '/reports/' + checkedId(p.id) + '/resolve'; body = { decision: p.decision, reason: p.reason };
      } else if (operation === 'releaseWithdraw') {
        if (!kinds.includes(p.kind) || typeof p.releaseId !== 'string' || typeof p.version !== 'string') fail('console_invalid_target');
        path = '/releases/withdraw'; body = { kind: p.kind, id: p.releaseId, version: p.version, reason: p.reason };
      } else if (operation === 'rework') {
        if (p.version && !/^[A-Za-z0-9][A-Za-z0-9._+-]{0,79}$/.test(p.version)) fail('console_invalid_target');
        if (p.preview !== undefined && p.preview !== null && typeof p.preview !== 'string') fail('console_invalid_target');
        path = '/submissions/' + checkedId(p.id) + '/rework';
        body = { reason: p.reason, ...(p.version ? { version: p.version } : {}), ...(p.preview ? { preview: p.preview } : {}) };
      } else fail('console_invalid_action');
    }
    const headers = { 'X-Admin-Key': key, Accept: operation === 'preview' ? 'image/png, image/jpeg, image/webp'
      : operation === 'publicPreview' ? 'image/png' : 'application/json' };
    if (body) headers['Content-Type'] = 'application/json';
    return { path: base + path, options: { method: body ? 'POST' : 'GET', headers,
      credentials: 'omit', cache: 'no-store', redirect: 'error', ...(body ? { body: JSON.stringify(body) } : {}) } };
  }
  function submission(value) {
    if (!object(value) || !sid(value.submissionId) || !statuses.includes(value.status) ||
        !object(value.owner) || typeof value.owner.username !== 'string' ||
        !object(value.metadata) || !kinds.includes(value.metadata.kind) ||
        !object(value.metadata.title) || typeof value.metadata.title.zh !== 'string' || typeof value.metadata.title.en !== 'string') fail();
    if (value.preview !== undefined) {
      const p = value.preview, m = value.metadata;
      if (!object(p) || typeof p.sha256 !== 'string' || !/^[a-f0-9]{64}$/.test(p.sha256) ||
          !Number.isSafeInteger(p.size) || p.size < 1 || p.size > 2097152 ||
          !Number.isSafeInteger(p.width) || !Number.isSafeInteger(p.height) || p.width < 1 || p.height < 1 ||
          p.width > 512 || p.height > 512 || p.width * p.height > 262144 ||
          typeof m.id !== 'string' || !/^[a-z0-9][a-z0-9-]{0,39}$/.test(m.id) ||
          typeof m.version !== 'string' || !/^[A-Za-z0-9][A-Za-z0-9._+-]{0,79}$/.test(m.version) ||
          typeof m.sha256 !== 'string' || !/^[a-f0-9]{64}$/.test(m.sha256) ||
          p.path !== '/market/workshop/' + m.kind + '/' + m.id + '/' + m.version + '/' + m.sha256 + '/preview/' + p.sha256 + '.png') fail();
    }
    return value;
  }
  function report(value) {
    if (!object(value) || !sid(value.reportId) || !['open', 'resolved'].includes(value.status) ||
        !kinds.includes(value.kind) || typeof value.id !== 'string' || typeof value.version !== 'string' ||
        typeof value.reason !== 'string' || !object(value.reporter) || typeof value.reporter.username !== 'string') fail();
    return value;
  }
  function pageData(value, view) {
    const field = view === 'submissions' ? 'submissions' : view === 'reports' ? 'reports' : 'events';
    if (!object(value) || !Array.isArray(value[field]) || value[field].length > 20 ||
        value.nextCursor !== null && !sid(value.nextCursor)) fail();
    const rows = value[field].map((row) => view === 'submissions' ? submission(row) : view === 'reports' ? report(row) :
      object(row) && sid(row.eventId) ? row : fail());
    return { rows, next: value.nextCursor };
  }
  function detail(value, id) {
    const item = submission(value && value.submission), inspection = value.inspection;
    if (item.submissionId !== id || typeof value.current !== 'boolean' || !object(inspection) ||
        !['valid', 'invalid', 'not_uploaded'].includes(inspection.status) ||
        !Array.isArray(inspection.checks) || !Array.isArray(inspection.files) || inspection.files.length > 100 ||
        inspection.nextFileCursor !== null && (typeof inspection.nextFileCursor !== 'string' || !/^(0|[1-9][0-9]*)$/.test(inspection.nextFileCursor))) fail();
    for (const file of inspection.files) {
      if (!object(file) || !Number.isSafeInteger(file.index) || file.index < 0 || typeof file.path !== 'string' ||
          !Number.isSafeInteger(file.size) || file.size < 0 || !Number.isSafeInteger(file.compressedSize) || file.compressedSize < 0) fail();
      if (file.preview !== null && (!object(file.preview) || !media.includes(file.preview.mediaType) ||
          !['full-png', 'structure-only'].includes(file.preview.validation) ||
          !Number.isSafeInteger(file.preview.width) || !Number.isSafeInteger(file.preview.height) || file.preview.width < 1 || file.preview.height < 1)) fail();
      if (file.previewIssue !== null && (!object(file.previewIssue) || typeof file.previewIssue.code !== 'string' || typeof file.previewIssue.message !== 'string')) fail();
    }
    if (inspection.checks.some((check) => !object(check) || !['pass', 'error', 'info'].includes(check.level) ||
        typeof check.code !== 'string' || typeof check.message !== 'string')) fail();
    return value;
  }
  function reportDetail(value, id) {
    const item = report(value && value.report), target = value.target;
    if (item.reportId !== id || !object(target) || !object(target.release) ||
        target.release.kind !== item.kind || target.release.id !== item.id || target.release.version !== item.version ||
        typeof target.current !== 'boolean' || target.withdrawal !== null && !object(target.withdrawal)) fail();
    return value;
  }
  function writeResult(value, command) {
    if (command.operation === 'review' || command.operation === 'withdraw') {
      const item = submission(value && value.submission);
      const expected = command.operation === 'withdraw' ? 'withdrawn' : command.params.decision === 'approve' ? 'approved' : 'rejected';
      if (item.submissionId !== command.params.id || item.status !== expected) fail();
    } else if (command.operation === 'rework') {
      const item = submission(value && value.submission);
      if (item.status !== 'approved') fail();
    } else if (command.operation === 'resolve') {
      const item = reportDetail(value, command.params.id).report;
      if (item.status !== 'resolved' || !object(item.resolution) || item.resolution.decision !== command.params.decision) fail();
    } else {
      const item = value && value.withdrawn;
      if (!object(item) || item.kind !== command.params.kind || item.id !== command.params.releaseId || item.version !== command.params.version) fail();
    }
    return value;
  }
  function failure(status, value, mutation) {
    const candidate = object(value) ? value.error : null;
    const code = typeof candidate === 'string' && /^workshop_[a-z0-9_]{1,100}$/.test(candidate)
      ? candidate : status ? 'console_http_' + status : 'console_network';
    return { code, status, unknown: !!mutation && (status === 0 || status >= 500 || status >= 300 && status < 400) };
  }
  function book(session) { return { session: session || 0, lanes: {} }; }
  function nextTicket(previous, lane, target) {
    const sequence = (previous.lanes[lane] || 0) + 1;
    return { book: { session: previous.session, lanes: { ...previous.lanes, [lane]: sequence } },
      ticket: Object.freeze({ session: previous.session, lane, sequence, target }) };
  }
  function current(previous, ticket, target) {
    return !!ticket && previous.session === ticket.session && previous.lanes[ticket.lane] === ticket.sequence && ticket.target === target;
  }
  function emptyPage(filters) {
    return { filters, rows: [], cursor: null, back: [], next: null, loaded: false, loading: false, error: null, pending: null };
  }
  function beginPage(previous, ticket, filters, cursor, back) {
    const changed = JSON.stringify(previous.filters) !== JSON.stringify(filters);
    const basePage = changed ? emptyPage(filters) : previous;
    return { ...basePage, loading: true, error: null, pending: { ticket, filters, cursor, back: back.slice() } };
  }
  function finishPage(previous, ticket, result, error) {
    if (!previous.pending || previous.pending.ticket !== ticket) return previous;
    if (error) return { ...previous, loading: false, pending: null, error };
    return { ...previous, ...result, cursor: previous.pending.cursor, back: previous.pending.back,
      filters: previous.pending.filters, loaded: true, loading: false, pending: null, error: null };
  }
  function writeState(target, error) {
    return { target, phase: !error ? 'acknowledged' : error.unknown ? 'unknown' : 'rejected', error: error || null,
      requiresRead: !!(error && error.unknown), observed: false };
  }
  function observed(previous, target) {
    return previous && previous.target === target ? { ...previous, requiresRead: false, observed: true } : previous;
  }
  function confirmation(operation, params, title, session, target, readTicket) {
    if (!reasonValid(params.reason)) fail('console_bad_reason');
    return Object.freeze({ operation, params: Object.freeze({ ...params }), title: plain(title), session, target, readTicket });
  }
  function canConfirm(value, previous, target, busy) {
    return !!value && !!value.readTicket && !busy && value.session === previous.session && value.target === target &&
      current(previous, value.readTicket, value.readTicket.target);
  }
  function previewBytes(bytes, type) {
    if (!media.includes(type) || !(bytes instanceof Uint8Array) || bytes.length > 8 * 1024 * 1024) return false;
    if (type === 'image/png') return bytes.length >= 8 && [137,80,78,71,13,10,26,10].every((value, i) => bytes[i] === value);
    if (type === 'image/jpeg') return bytes.length >= 3 && bytes[0] === 255 && bytes[1] === 216 && bytes[2] === 255;
    return bytes.length >= 12 && [82,73,70,70].every((value, i) => bytes[i] === value) && [87,69,66,80].every((value, i) => bytes[i + 8] === value);
  }
  const statusName = (value) => ({ draft: 'Not uploaded yet', pending: 'Pending review', approved: 'Approved', rejected: 'Rejected', withdrawn: 'Withdrawn', open: 'Unhandled', resolved: 'Handled' }[value] || plain(value));
  const kindName = (value) => ({ pet: 'Pixel pet', companion: 'Live2D Companion', theme: 'Theme pack' }[value] || plain(value));
  const actor = (value) => value === 'admin' ? 'Manage key holders (admin)' : object(value)
    ? plain(value.username) + ' · GitHub · User ' + plain(value.accountId) : plain(value);
  const size = (value) => Number.isSafeInteger(value) && value >= 0 ? value.toLocaleString('zh-CN') + ' bytes' : plain(value);
  function validation(value) {
    if (!value) return 'No passed package verification records yet';
    return plain(value.validator) + ';' + plain(value.files) + ' files; after expanding ' + size(value.expandedBytes);
  }
  return Object.freeze({ request, submission, report, pageData, detail, reportDetail, writeResult, failure,
    book, nextTicket, current, emptyPage, beginPage, finishPage, writeState, observed, confirmation, canConfirm,
    reasonValid, previewBytes, text, plain, jsonText, statusName, kindName, actor, size, validation });
})();
/* WORKSHOP_ADMIN_LOGIC_END */

/* WORKSHOP_ADMIN_UI_START */
(() => {
  const L = adminLogic;
  const byId = (id) => document.getElementById(id);
  const views = ['submissions', 'reports', 'audit'];
  let secret = '', connected = false, activeView = 'submissions', tickets = L.book(0), mutation = null, offered = null;
  let pages = initialPages(), selectedSubmission = null, submissionDetail = null, submissionTicket = null;
  let submissionLoading = false, submissionError = null, selectedReport = null, reportDetail = null, reportTicket = null;
  let reportLoading = false, reportError = null, imageUrl = null, imageTarget = null, focusBeforeConfirmation = null;
  let publicImageUrl = null, publicImageTarget = null, publicImageLoading = false, publicImageReady = false;
  const controllers = new Map(), writes = new Map();
  function initialPages() {
    return { submissions: L.emptyPage({ status: 'pending', kind: '' }),
      reports: L.emptyPage({ status: 'open', kind: '' }), audit: L.emptyPage({}) };
  }
  /* WORKSHOP_ADMIN_TEXT_DOM_START */
  function node(tag, value, className) {
    const element = document.createElement(tag);
    if (value !== undefined) L.text(element, value);
    if (className) element.className = className;
    return element;
  }
  function pair(parent, label, value) {
    const line = node('p', undefined, 'pair');
    line.append(node('strong', label + ':'), document.createTextNode(L.plain(value)));
    parent.append(line);
  }
  /* WORKSHOP_ADMIN_TEXT_DOM_END */
  function actionButton(label, listener) {
    const button = node('button', label); button.type = 'button'; button.disabled = !!mutation;
    button.addEventListener('click', listener); return button;
  }
  function notice(id, message, error) {
    const element = byId(id);
    element.hidden = !message;
    element.className = error ? 'notice error' : 'notice';
    L.text(element, message || '');
  }
  function errorText(error) {
    const messages = {
      console_invalid_key: 'Enter an admin key of 32 to 4096 characters. The key will not be automatically trimmed or saved.',
      console_bad_reason: 'Enter a non-empty reason of no more than 2000 Unicode characters; do not include newlines or control characters.',
      console_invalid_target: 'The current object is invalid; please read it again before operating.',
      console_invalid_filter: 'Invalid filter conditions. Please select again.',
      console_bad_response: 'The server response does not match the current API; please re-read and check the deployed version.',
      console_network: 'The network request could not complete. Check your connection and manually retry reading.',
      console_timeout: 'The request timed out; manually refresh the specific object to check its status.',
      console_preview_type: 'This response is not an allowed PNG, JPEG, or WebP image and was not displayed.',
      console_preview_size: 'The image exceeds the 8 MiB preview limit and wasn\'t displayed.',
      console_public_preview_type: 'Public previews must be PNG; this response wasn\'t displayed.',
      console_public_preview_integrity: 'The public preview\'s byte count or digest doesn\'t match this submission\'s registration, so it wasn\'t shown. Please reread the submission and verify.',
      console_public_preview_dimensions: 'The pixel dimensions in the public preview PNG header do not match this submission\'s registration; not displayed.',
      console_confirmation_stale: 'The object shown at confirmation has changed; read it again and confirm once more.',
      workshop_admin_auth_required: 'Admin key failed validation; please enter it again.',
      workshop_admin_unavailable: 'The server has not correctly configured the management key; check the deployment settings.',
      workshop_state_conflict: 'The server status has changed; refresh this item and reassess.',
      workshop_submission_state: 'Submission status has changed; please refresh this entry.',
      workshop_report_state: 'This report already has a different resolution; refresh the item.',
      workshop_rate_limited: 'Too many requests, please retry manually later.',
      workshop_preview_unsupported: 'This file does not support secure image preview; you can still view the file list.'
    };
    const code = error && typeof error.code === 'string' ? error.code : 'console_bad_response';
    return (messages[code] || 'The request didn\'t succeed; check the error code and retry reading.') + '\nError code:' + code;
  }
  function next(lane, target) {
    const old = controllers.get(lane); if (old) old.abort();
    const value = L.nextTicket(tickets, lane, target); tickets = value.book; return value.ticket;
  }
  const current = (ticket, target) => connected && L.current(tickets, ticket, target);
  async function request(operation, params, lane) {
    const plan = L.request(operation, params, secret), controller = new AbortController();
    controllers.set(lane, controller);
    let timedOut = false;
    const timer = setTimeout(() => { timedOut = true; controller.abort(); }, 30000);
    const isWrite = plan.options.method === 'POST';
    try {
      const response = await fetch(plan.path, { ...plan.options, signal: controller.signal });
      if (!response.ok) {
        let body = null; try { body = await response.json(); } catch (_) { /* Stable status only. */ }
        throw L.failure(response.status, body, isWrite);
      }
      if (operation === 'preview') {
        const type = (response.headers.get('content-type') || '').split(';')[0].trim().toLowerCase();
        if (type !== params.mediaType || !['image/png', 'image/jpeg', 'image/webp'].includes(type)) {
          controller.abort(); throw { code: 'console_preview_type', unknown: false };
        }
        const length = Number(response.headers.get('content-length'));
        if (Number.isFinite(length) && length > 8 * 1024 * 1024) {
          controller.abort(); throw { code: 'console_preview_size', unknown: false };
        }
        const bytes = new Uint8Array(await response.arrayBuffer());
        if (bytes.length > 8 * 1024 * 1024) throw { code: 'console_preview_size', unknown: false };
        if (!L.previewBytes(bytes, type)) throw { code: 'console_preview_type', unknown: false };
        return new Blob([bytes], { type });
      }
      if (operation === 'publicPreview') {
        const descriptor = params.preview;
        const type = (response.headers.get('content-type') || '').split(';')[0].trim().toLowerCase();
        if (type !== 'image/png') { controller.abort(); throw { code: 'console_public_preview_type', unknown: false }; }
        const length = response.headers.get('content-length');
        if (length !== null && (!/^(0|[1-9][0-9]*)$/.test(length) || Number(length) !== descriptor.size)) {
          controller.abort(); throw { code: 'console_public_preview_integrity', unknown: false };
        }
        if (!response.body || typeof response.body.getReader !== 'function') throw { code: 'console_bad_response', unknown: false };
        const reader = response.body.getReader(), chunks = []; let size = 0;
        try {
          for (;;) {
            const chunk = await reader.read(); if (chunk.done) break;
            size += chunk.value.length;
            if (size > descriptor.size || size > 2097152) {
              await reader.cancel(); throw { code: 'console_public_preview_integrity', unknown: false };
            }
            chunks.push(chunk.value);
          }
        } finally { reader.releaseLock(); }
        if (size !== descriptor.size) throw { code: 'console_public_preview_integrity', unknown: false };
        const bytes = new Uint8Array(size); let offset = 0;
        for (const chunk of chunks) { bytes.set(chunk, offset); offset += chunk.length; }
        if (!L.previewBytes(bytes, type)) throw { code: 'console_public_preview_type', unknown: false };
        const digest = new Uint8Array(await crypto.subtle.digest('SHA-256', bytes));
        const hash = Array.from(digest, value => value.toString(16).padStart(2, '0')).join('');
        if (hash !== descriptor.sha256) throw { code: 'console_public_preview_integrity', unknown: false };
        // Descriptor dimensions are PNG IHDR pixels. Browser natural dimensions
        // may be orientation/density corrected; they are not this byte contract.
        if (bytes.length < 33) throw { code: 'console_public_preview_type', unknown: false };
        const header = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
        if (header.getUint32(8) !== 13 || String.fromCharCode(...bytes.subarray(12, 16)) !== 'IHDR') {
          throw { code: 'console_public_preview_type', unknown: false };
        }
        if (header.getUint32(16) !== descriptor.width || header.getUint32(20) !== descriptor.height) {
          throw { code: 'console_public_preview_dimensions', unknown: false };
        }
        return new Blob([bytes], { type });
      }
      try { return await response.json(); }
      catch (_) { throw { code: 'console_bad_response', unknown: isWrite }; }
    } catch (error) {
      if (error && typeof error.code === 'string') throw error;
      throw { code: timedOut ? 'console_timeout' : 'console_network', unknown: isWrite };
    } finally {
      clearTimeout(timer);
      if (controllers.get(lane) === controller) controllers.delete(lane);
    }
  }
  function authFailure(error) {
    if (error && error.status === 401) { logout(errorText(error)); return true; }
    return false;
  }
  function clearPreview() {
    next('preview', null); imageTarget = null;
    const image = byId('preview-image'); image.onload = null; image.onerror = null;
    image.removeAttribute('src'); image.hidden = true;
    if (imageUrl) { URL.revokeObjectURL(imageUrl); imageUrl = null; }
    byId('preview').hidden = true; notice('preview-status', '');
  }
  function clearPublicPreview() {
    next('publicPreview', null); publicImageTarget = null; publicImageLoading = false; publicImageReady = false;
    const image = byId('public-preview-image'); image.onload = null; image.onerror = null;
    image.removeAttribute('src'); image.hidden = true;
    if (publicImageUrl) { URL.revokeObjectURL(publicImageUrl); publicImageUrl = null; }
    byId('public-preview').hidden = true; byId('public-preview-retry').hidden = true;
    L.text(byId('public-preview-caption'), ''); notice('public-preview-status', '');
  }
  function closeConfirmation() {
    next('confirmation', null);
    offered = null; byId('confirm').hidden = true;
    if (focusBeforeConfirmation && focusBeforeConfirmation.isConnected) focusBeforeConfirmation.focus();
    focusBeforeConfirmation = null;
  }
  function clearSubmission() {
    next('submission', null); clearPreview(); clearPublicPreview(); selectedSubmission = null; submissionDetail = null;
    submissionTicket = null; submissionError = null; submissionLoading = false;
    byId('review-reason').value = ''; byId('submission-detail').hidden = true;
  }
  function clearReport() {
    next('report', null); selectedReport = null; reportDetail = null;
    reportTicket = null; reportError = null; reportLoading = false;
    byId('report-reason').value = ''; byId('report-detail').hidden = true;
  }
  function logout(message) {
    secret = ''; connected = false; tickets = L.book(tickets.session + 1);
    for (const controller of controllers.values()) controller.abort(); controllers.clear();
    mutation = null; writes.clear(); closeConfirmation(); clearSubmission(); clearReport(); pages = initialPages();
    byId('admin-key').value = ''; byId('console').hidden = true; byId('auth').hidden = false;
    for (const view of views) byId(view + '-rows').replaceChildren();
    byId('submission-metadata').textContent = ''; byId('submission-summary').replaceChildren();
    byId('submission-files').replaceChildren(); byId('submission-checks').replaceChildren();
    byId('report-content').replaceChildren(); notice('global-notice', ''); notice('auth-error', message || '', !!message);
  }
  async function connect() {
    const entered = byId('admin-key').value; byId('admin-key').value = '';
    if (entered.length < 32 || entered.length > 4096) {
      notice('auth-error', errorText({ code: 'console_invalid_key' }), true); return;
    }
    logout(); secret = entered; connected = true; activeView = 'submissions';
    byId('auth').hidden = true; byId('console').hidden = false;
    byId('submission-status').value = 'pending'; byId('submission-kind').value = '';
    byId('report-status').value = 'open'; byId('report-kind').value = '';
    showView('submissions'); await loadPage('submissions', null, [], { status: 'pending', kind: '' });
  }
  function showView(view) {
    if (!connected || mutation) return;
    closeConfirmation(); clearPreview(); activeView = view;
    for (const item of views) {
      byId('view-' + item).hidden = item !== view;
      byId('tab-' + item).setAttribute('aria-pressed', item === view ? 'true' : 'false');
    }
    updateControls();
  }
  function filters(view) {
    if (view === 'audit') return {};
    const prefix = view === 'submissions' ? 'submission' : 'report';
    return { status: byId(prefix + '-status').value, kind: byId(prefix + '-kind').value };
  }
  function updateControls() {
    for (const view of views) {
      const page = pages[view], busy = !!mutation || page.loading;
      byId('tab-' + view).disabled = !!mutation;
      byId(view + '-refresh').disabled = busy;
      byId(view + '-prev').disabled = busy || !page.back.length;
      byId(view + '-next').disabled = busy || !page.next;
    }
    for (const id of ['submission-status', 'submission-kind', 'report-status', 'report-kind']) byId(id).disabled = !!mutation;
    byId('submission-refresh').disabled = !!mutation || submissionLoading;
    byId('rework').disabled = !!mutation || submissionLoading || !!submissionError || !submissionDetail ||
      !submissionDetail.submission.submittedAt || !!(writes.get('submission:' + selectedSubmission) || {}).requiresRead;
    byId('report-refresh').disabled = !!mutation || reportLoading;
    byId('files-more').disabled = !!mutation || submissionLoading;
    const subBlocked = !!mutation || submissionLoading || !!submissionError || !submissionDetail ||
      !!(writes.get('submission:' + selectedSubmission) || {}).requiresRead;
    const status = submissionDetail && submissionDetail.submission.status;
    byId('approve').disabled = subBlocked || status !== 'pending' || submissionDetail.inspection.status !== 'valid' ||
      !!submissionDetail.submission.preview && !publicImageReady;
    byId('public-preview-retry').disabled = !!mutation || submissionLoading || !!submissionError || publicImageLoading;
    byId('reject').disabled = subBlocked || status !== 'pending';
    byId('withdraw').disabled = subBlocked || status === 'withdrawn';
    byId('approve').hidden = status !== 'pending'; byId('reject').hidden = status !== 'pending';
    byId('withdraw').hidden = !status || status === 'withdrawn'; byId('review-reason').disabled = !!mutation || submissionLoading;
    const reportBlocked = !!mutation || reportLoading || !!reportError || !reportDetail ||
      !!(writes.get('report:' + selectedReport) || {}).requiresRead;
    byId('resolve-handled').disabled = reportBlocked || reportDetail.report.status !== 'open';
    byId('resolve-dismissed').disabled = reportBlocked || reportDetail.report.status !== 'open';
    byId('report-withdraw').disabled = reportBlocked || !!reportDetail.target.withdrawal;
    byId('report-reason').disabled = !!mutation || reportLoading;
    for (const button of document.querySelectorAll('#submission-files button')) button.disabled = !!mutation || submissionLoading;
    for (const view of views) {
      for (const button of byId(view + '-rows').querySelectorAll('button')) button.disabled = !!mutation;
    }
  }
  async function loadPage(view, cursor, back, selectedFilters) {
    if (!connected || mutation) return;
    closeConfirmation();
    if (view === 'submissions') clearSubmission();
    if (view === 'reports') clearReport();
    const page = pages[view], desired = selectedFilters || filters(view);
    const ticket = next('list:' + view, view);
    pages[view] = L.beginPage(page, ticket, desired, cursor === undefined ? page.cursor : cursor,
      back === undefined ? page.back : back);
    renderPage(view);
    try {
      const value = await request(view, { ...desired, cursor: pages[view].pending.cursor }, 'list:' + view);
      if (!current(ticket, view)) return;
      const parsed = L.pageData(value, view);
      pages[view] = L.finishPage(pages[view], ticket, parsed, null);
    } catch (error) {
      if (!current(ticket, view) || authFailure(error)) return;
      pages[view] = L.finishPage(pages[view], ticket, null, error);
    }
    if (current(ticket, view)) renderPage(view);
  }
  function renderPage(view) {
    const page = pages[view], root = byId(view + '-rows'); root.replaceChildren();
    const message = page.loading ? 'Reading...' : page.error ? errorText(page.error) + (page.rows.length ? '\nThe content from the last read is kept below.' : '') :
      page.loaded && !page.rows.length ? 'There are no records on this page.' : '';
    notice(view + '-status', message, !!page.error);
    for (const item of page.rows) {
      const row = node('article', undefined, 'row');
      if (view === 'submissions') {
        row.append(node('span', L.statusName(item.status), 'badge'), node('h3', item.metadata.title.zh));
        pair(row, 'English name', item.metadata.title.en); pair(row, 'Author', L.actor(item.owner));
        pair(row, 'Type', L.kindName(item.metadata.kind)); pair(row, 'Archive size', L.size(item.metadata.size));
        pair(row, 'Submitted at (UTC)', item.submittedAt || item.createdAt); pair(row, 'Checksum digest', L.validation(item.validation));
        pair(row, 'Submission ID', item.submissionId);
        row.append(actionButton('View this submission', () => { if (!mutation) return openSubmission(item.submissionId); }));
      } else if (view === 'reports') {
        row.append(node('span', L.statusName(item.status), 'badge'), node('h3', L.kindName(item.kind) + ' · ' + item.id + ' · ' + item.version));
        pair(row, 'Reporter', L.actor(item.reporter)); pair(row, 'Reported at (UTC)', item.createdAt); pair(row, 'Report reason', item.reason);
        row.append(actionButton('View and handle reports', () => { if (!mutation) return openReport(item.reportId); }));
      } else {
        const names = { create: 'Create submission', submit: 'Upload and submit', approve: 'Approve', reject: 'Reject submission', withdraw: 'Recall', report: 'Create report', resolve_report: 'Handle report' };
        row.append(node('h3', names[item.action] || item.action)); pair(row, 'Subject', L.actor(item.actor)); pair(row, 'Time (UTC)', item.at);
        if (item.submissionId) pair(row, 'Submission ID', item.submissionId);
        if (item.releaseId) pair(row, 'Version ID', item.releaseId);
        if (item.reportId) pair(row, 'Report ID', item.reportId);
        if (item.reason !== undefined) pair(row, 'Reason', item.reason);
        pair(row, 'Audit ID', item.eventId);
      }
      root.append(row);
    }
    updateControls();
  }
  function writeNotice(target) {
    const entry = writes.get(target);
    if (!entry) return '';
    if (entry.phase === 'unknown') return entry.observed
      ? 'The result of the previous write request is still unknown; the current state has now been re-read. What is shown here is the current observation; it is not taken as proof that the previous request succeeded.'
      : 'The write request didn\'t get a confirmable response and may have taken effect. Click this item\'s refresh button first to check the current state; it won\'t automatically resubmit.';
    if (entry.phase === 'acknowledged') return entry.observed
      ? 'The server has confirmed this operation; below is the state re-read afterward.'
      : 'The server has confirmed this operation; the current details have not been successfully reread yet; refresh to verify.';
    return 'The server rejected this operation.' + errorText(entry.error);
  }
  function reconcileRow(view, item) {
    const field = view === 'submissions' ? 'submissionId' : 'reportId';
    const page = pages[view];
    const keep = (!page.filters.status || page.filters.status === item.status) &&
      (!page.filters.kind || page.filters.kind === (view === 'submissions' ? item.metadata.kind : item.kind));
    pages[view] = { ...page, rows: page.rows.flatMap((row) => row[field] === item[field] ? keep ? [item] : [] : [row]) };
    renderPage(view);
  }
  async function openSubmission(id, appendFiles, afterWrite) {
    if (!connected || mutation && !afterWrite) return;
    closeConfirmation(); clearPreview();
    const same = selectedSubmission === id;
    if (!same) {
      submissionDetail = null; submissionTicket = null; byId('review-reason').value = '';
      byId('rework-version').value = ''; byId('rework-preview').value = '';
    }
    const previous = same ? submissionDetail : null;
    const cursor = appendFiles && previous ? previous.inspection.nextFileCursor : null;
    if (appendFiles && !cursor) return;
    clearPublicPreview();
    selectedSubmission = id; submissionLoading = true; submissionError = null;
    const ticket = next('submission', id); renderSubmission();
    try {
      const value = L.detail(await request('submission', { id, filesCursor: cursor }, 'submission'), id);
      if (!current(ticket, selectedSubmission)) return;
      if (appendFiles && previous) {
        if (value.submission.metadata.sha256 !== previous.submission.metadata.sha256 ||
            value.submission.metadata.size !== previous.submission.metadata.size) throw { code: 'console_bad_response', unknown: false };
        const files = new Map(previous.inspection.files.map((file) => [file.index, file]));
        for (const file of value.inspection.files) files.set(file.index, file);
        value.inspection.files = Array.from(files.values());
      }
      submissionDetail = value; submissionTicket = ticket; submissionLoading = false;
      const target = 'submission:' + id; if (writes.has(target)) writes.set(target, L.observed(writes.get(target), target));
      reconcileRow('submissions', value.submission);
    } catch (error) {
      if (!current(ticket, selectedSubmission) || authFailure(error)) return;
      submissionLoading = false; submissionError = error;
    }
    if (current(ticket, selectedSubmission)) {
      renderSubmission();
      if (!submissionError) await openPublicPreview(id, afterWrite);
    }
  }
  function renderSubmission() {
    byId('submission-detail').hidden = !selectedSubmission;
    const root = byId('submission-summary'), checks = byId('submission-checks'), files = byId('submission-files');
    root.replaceChildren(); checks.replaceChildren(); files.replaceChildren();
    const messages = [writeNotice('submission:' + selectedSubmission)];
    if (submissionLoading) messages.push('Reading submission details...');
    if (submissionError) messages.push(errorText(submissionError) + (submissionDetail ? '\nKeep the previous details; review operations cannot be performed until re-reading succeeds.' : ''));
    notice('submission-status-text', messages.filter(Boolean).join('\n'), !!submissionError ||
      !!(writes.get('submission:' + selectedSubmission) || {}).requiresRead);
    if (!submissionDetail) {
      byId('submission-metadata').textContent = ''; L.text(byId('files-status'), 'File list has not been read yet.');
      byId('files-more').hidden = true; updateControls(); return;
    }
    const item = submissionDetail.submission, inspection = submissionDetail.inspection;
    root.append(node('h3', item.metadata.title.zh)); pair(root, 'English name', item.metadata.title.en);
    pair(root, 'Status', L.statusName(item.status)); pair(root, 'Current release points to', submissionDetail.current ? 'Yes (public availability is still affected by feature flags)' : 'No (approved does not mean current release points to it)');
    pair(root, 'Submission ID', item.submissionId); pair(root, 'Author', L.actor(item.owner)); pair(root, 'Type', L.kindName(item.metadata.kind));
    pair(root, 'Work ID / Version', item.metadata.id + ' / ' + item.metadata.version); pair(root, 'Metadata author', item.metadata.author);
    pair(root, 'License', item.metadata.license); pair(root, 'Source (text only)', item.metadata.source);
    pair(root, 'Archive size', L.size(item.metadata.size)); pair(root, 'SHA-256', item.metadata.sha256);
    pair(root, 'Created at (UTC)', item.createdAt); pair(root, 'Submitted at (UTC)', item.submittedAt); pair(root, 'Updated at (UTC)', item.updatedAt);
    if (item.review) { pair(root, 'Reviewed at (UTC)', item.review.at); pair(root, 'Review reason', item.review.reason); }
    if (item.withdrawal) { pair(root, 'Withdrawn at (UTC)', item.withdrawal.at); pair(root, 'Withdrawal reason', item.withdrawal.reason); }
    L.text(byId('submission-metadata'), L.jsonText(item.metadata));
    pair(checks, 'Package check result', ({ valid: 'Passed structure check', invalid: 'Structure check failed', not_uploaded: 'Not uploaded yet' })[inspection.status]);
    pair(checks, 'Validator', inspection.validator); if (inspection.summary) pair(checks, 'Summary', L.validation(inspection.summary));
    for (const check of inspection.checks) {
      const row = node('div', undefined, 'row');
      pair(row, ({ pass: 'Passed', error: 'Error', info: 'Description' })[check.level] || 'Check', check.code); pair(row, 'Content', check.message); checks.append(row);
    }
    for (const file of inspection.files) {
      const row = node('li'); row.append(node('code', file.path, 'path'));
      pair(row, 'Expanded size', L.size(file.size)); pair(row, 'Compressed size', L.size(file.compressedSize));
      if (file.preview) {
        pair(row, 'Image size', file.preview.width + ' × ' + file.preview.height);
        pair(row, 'Preview validation', file.preview.validation === 'full-png' ? 'PNG passed full verification' : 'Only format structure and dimensions were checked; browser decoding may still fail');
        row.append(actionButton('Preview this image', () => { if (!mutation && !submissionLoading) return openPreview(item.submissionId, file); }));
      } else if (file.previewIssue) {
        pair(row, 'No preview available', file.previewIssue.message); pair(row, 'Hint code', file.previewIssue.code);
      } else pair(row, 'Preview', 'Only list files; do not execute scripts or models, and do not render other files.');
      files.append(row);
    }
    L.text(byId('files-status'), 'Shown ' + inspection.files.length + ' files.' +
      (inspection.nextFileCursor !== null ? 'There are more files to load.' : 'The current list has been fully read.'));
    byId('files-more').hidden = inspection.nextFileCursor === null;
    updateControls();
  }
  async function openPreview(id, file) {
    if (!connected || mutation || submissionLoading || selectedSubmission !== id || !file.preview) return;
    clearPreview(); imageTarget = id + ':' + file.index;
    const target = imageTarget, ticket = next('preview', target); byId('preview').hidden = false;
    L.text(byId('preview-caption'), file.path + '\n' + (file.preview.validation === 'full-png'
      ? 'PNG has passed full server validation.' : 'JPEG / WebP only pass server structure and size checks; that is not the same as full pixel-decode verification.'));
    notice('preview-status', 'Reading this image...');
    try {
      const blob = await request('preview', { id, file: file.index, mediaType: file.preview.mediaType }, 'preview');
      if (!current(ticket, imageTarget) || selectedSubmission !== id) return;
      const url = URL.createObjectURL(blob);
      if (!current(ticket, imageTarget) || selectedSubmission !== id) { URL.revokeObjectURL(url); return; }
      imageUrl = url; const image = byId('preview-image');
      image.onload = () => {
        if (!current(ticket, imageTarget) || imageUrl !== url) return;
        image.hidden = false; notice('preview-status', '');
      };
      image.onerror = () => {
        if (!current(ticket, imageTarget) || imageUrl !== url) return;
        image.hidden = true; image.removeAttribute('src'); URL.revokeObjectURL(url); imageUrl = null;
        notice('preview-status', 'The browser could not decode this image. The file list is still available; you can close the preview and read it again manually; it will not retry automatically.', true);
      };
      image.src = url;
    } catch (error) {
      if (!current(ticket, imageTarget) || selectedSubmission !== id || authFailure(error)) return;
      notice('preview-status', errorText(error), true);
    }
  }
  async function openPublicPreview(id, afterWrite) {
    if (!connected || mutation && !afterWrite || submissionLoading || submissionError || selectedSubmission !== id || !submissionDetail) return;
    closeConfirmation(); clearPublicPreview();
    const descriptor = submissionDetail.submission.preview, readTicket = submissionTicket;
    byId('public-preview').hidden = false;
    if (!descriptor) {
      L.text(byId('public-preview-caption'), 'There is no registered public preview image this time; after approval, images from other submissions or old versions will not be borrowed.');
      updateControls(); return;
    }
    publicImageTarget = id + ':' + descriptor.sha256;
    const target = publicImageTarget, ticket = next('publicPreview', target);
    const matches = () => current(ticket, publicImageTarget) && selectedSubmission === id && submissionTicket === readTicket;
    publicImageLoading = true; byId('public-preview-retry').hidden = false;
    L.text(byId('public-preview-caption'), 'This is the image shown after this submission is approved.' + '\n' + descriptor.width + ' × ' + descriptor.height +
      ';' + L.size(descriptor.size) + '\nSHA-256:' + descriptor.sha256);
    notice('public-preview-status', 'Reading this public preview; approval cannot be granted until the image displays successfully.'); updateControls();
    try {
      const blob = await request('publicPreview', { id, preview: descriptor }, 'publicPreview');
      if (!matches()) return;
      const url = URL.createObjectURL(blob);
      if (!matches()) { URL.revokeObjectURL(url); return; }
      publicImageUrl = url; const image = byId('public-preview-image');
      const decodeFailure = (message) => {
        if (!matches() || publicImageUrl !== url) return;
        image.onload = null; image.onerror = null; image.hidden = true; image.removeAttribute('src');
        URL.revokeObjectURL(url); publicImageUrl = null; publicImageReady = false;
        notice('public-preview-status', message + '\nYou can manually reread the image; metadata, file list, and reject operations are still available.', true); updateControls();
      };
      image.onload = () => {
        if (!matches() || publicImageUrl !== url) return;
        publicImageReady = true; image.hidden = false; notice('public-preview-status', 'Verified the registered image digest and PNG pixel dimensions for this time; the image has loaded—please review the content before deciding.'); updateControls();
      };
      image.onerror = () => decodeFailure('The browser could not decode this public preview image.');
      image.src = url;
    } catch (error) {
      if (!matches() || authFailure(error)) return;
      notice('public-preview-status', errorText(error) + '\nYou can manually re-read the image.', true);
    } finally {
      if (matches()) { publicImageLoading = false; updateControls(); }
    }
  }
  async function openReport(id, afterWrite) {
    if (!connected || mutation && !afterWrite) return;
    closeConfirmation();
    if (selectedReport !== id) { reportDetail = null; reportTicket = null; byId('report-reason').value = ''; }
    selectedReport = id; reportLoading = true; reportError = null;
    const ticket = next('report', id); renderReport();
    try {
      const value = L.reportDetail(await request('report', { id }, 'report'), id);
      if (!current(ticket, selectedReport)) return;
      reportDetail = value; reportTicket = ticket; reportLoading = false;
      const target = 'report:' + id; if (writes.has(target)) writes.set(target, L.observed(writes.get(target), target));
      reconcileRow('reports', value.report);
    } catch (error) {
      if (!current(ticket, selectedReport) || authFailure(error)) return;
      reportLoading = false; reportError = error;
    }
    if (current(ticket, selectedReport)) renderReport();
  }
  function renderReport() {
    byId('report-detail').hidden = !selectedReport; const root = byId('report-content'); root.replaceChildren();
    const messages = [writeNotice('report:' + selectedReport)];
    if (reportLoading) messages.push('Reading report and target version...');
    if (reportError) messages.push(errorText(reportError) + (reportDetail ? '\nKeep the previous details; cannot process until re-reading succeeds.' : ''));
    notice('report-status-text', messages.filter(Boolean).join('\n'), !!reportError ||
      !!(writes.get('report:' + selectedReport) || {}).requiresRead);
    if (!reportDetail) { updateControls(); return; }
    const item = reportDetail.report, target = reportDetail.target;
    pair(root, 'Report ID', item.reportId); pair(root, 'Processing status', L.statusName(item.status)); pair(root, 'Reporter', L.actor(item.reporter));
    pair(root, 'Reported at (UTC)', item.createdAt); pair(root, 'Report reason', item.reason); pair(root, 'Type', L.kindName(item.kind));
    pair(root, 'Work ID / Version', item.id + ' / ' + item.version); pair(root, 'Current release points to', target.current ? 'Yes (public availability is still affected by feature flags)' : 'No');
    pair(root, 'Version author', L.actor(target.release.owner)); pair(root, 'Version SHA-256', target.release.sha256);
    pair(root, 'Version archive size', L.size(target.release.size)); pair(root, 'Approved at (UTC)', target.release.approvedAt);
    if (target.withdrawal) { pair(root, 'Version withdrawal time (UTC)', target.withdrawal.at); pair(root, 'Version withdrawal reason', target.withdrawal.reason); }
    else pair(root, 'Version withdrawal status', 'Not withdrawn yet');
    if (item.resolution) {
      pair(root, 'Processing result', item.resolution.decision === 'handled' ? 'Handled' : 'Not handled'); pair(root, 'Handler', L.actor(item.resolution.actor));
      pair(root, 'Processed at (UTC)', item.resolution.at); pair(root, 'Processing reason', item.resolution.reason);
    }
    updateControls();
  }
  function displayedTarget() {
    return activeView === 'submissions' ? 'submission:' + selectedSubmission : activeView === 'reports' ? 'report:' + selectedReport : '';
  }
  function previewFile() {
    const input = byId('rework-preview'), file = input.files && input.files[0];
    if (!file) return Promise.resolve(null);
    if (file.type !== 'image/png' || file.size > 2097152) return Promise.reject({ code: 'console_bad_preview', unknown: false });
    return new Promise((resolve, reject) => {
      const reader = new FileReader();
      reader.onload = () => {
        const value = String(reader.result || ''), comma = value.indexOf(',');
        if (comma < 0) reject({ code: 'console_bad_preview', unknown: false }); else resolve(value.slice(comma + 1));
      };
      reader.onerror = () => reject({ code: 'console_bad_preview', unknown: false });
      reader.readAsDataURL(file);
    });
  }
  async function offerAction(operation, decision) {
    if (!connected || mutation) return;
    const offerTicket = next('confirmation', null);
    let params, title, impact, target, readTicket, view, id;
    if (operation === 'rework') {
      if (activeView !== 'submissions' || !submissionDetail || submissionLoading || submissionError) return;
      const item = submissionDetail.submission;
      if (!item.submittedAt) return;
      const nextVersion = byId('rework-version').value.trim();
      readTicket = submissionTicket;
      let preview, previewError = null;
      try { preview = await previewFile(); } catch (error) { previewError = error; }
      if (!current(offerTicket, null) || !current(readTicket, item.submissionId) || activeView !== 'submissions' || mutation) return;
      if (previewError) { notice('global-notice', errorText(previewError), true); return; }
      id = item.submissionId; target = 'submission:' + id; view = 'submissions';
      params = { id, reason: byId('review-reason').value, ...(nextVersion ? { version: nextVersion } : {}), ...(preview ? { preview } : {}) };
      title = item.metadata.title.zh + ' · ' + item.metadata.kind + ' / ' + item.metadata.id + ' / ' + item.metadata.version + '\nSubmit ' + id
        + (nextVersion ? '\nNew version:' + nextVersion : '');
      impact = 'Use this submission\'s existing archive to generate a new record and publish it directly; authorship remains unchanged.' +
        (preview ? '\nUse the preview image selected this time as the public preview.' : '\nThe preview image is regenerated by the server according to the in-package declaration; if there is no declaration, no preview is published.') +
        (item.status === 'pending' ? '\nThe original pending-review record will be replaced by this one.' : '\nThe original record is kept as history.');
    } else if (operation === 'review' || operation === 'withdraw') {
      if (activeView !== 'submissions' || !submissionDetail || submissionLoading || submissionError) return;
      const item = submissionDetail.submission;
      if (operation === 'review' && (item.status !== 'pending' || decision === 'approve' &&
          (submissionDetail.inspection.status !== 'valid' || !!item.preview && !publicImageReady)) ||
          operation === 'withdraw' && item.status === 'withdrawn') return;
      id = item.submissionId; target = 'submission:' + id; view = 'submissions'; readTicket = submissionTicket;
      params = { id, ...(decision ? { decision } : {}), reason: byId('review-reason').value };
      title = item.metadata.title.zh + ' · ' + item.metadata.kind + ' / ' + item.metadata.id + ' / ' + item.metadata.version + '\nSubmit ' + id;
      impact = operation === 'withdraw' ? (item.status === 'approved'
        ? 'Revoke all approved records for this version and stop public distribution; it will not automatically roll back to an older version.'
        : 'Withdraw this submission and keep the record. If this submission has already been approved when the server processes it, all approved records of the same version will be withdrawn and public distribution stopped; otherwise only this record is terminated, and other publications are unaffected. It will not automatically fall back to an older version.')
        : decision === 'approve' ? 'Approve and set this version as the current release target; public availability is still affected by feature flags. Please confirm the metadata, license, file check results, and this public preview.' +
          (item.preview ? '\nImage SHA-256 for this time:' + item.preview.sha256 : '\nNo public preview image will be published this time.') : 'Reject this pending submission and record the reason below.';
    } else {
      if (activeView !== 'reports' || !reportDetail || reportLoading || reportError) return;
      const item = reportDetail.report;
      if (operation === 'resolve' && item.status !== 'open' || operation === 'releaseWithdraw' && reportDetail.target.withdrawal) return;
      id = item.reportId; target = 'report:' + id; view = 'reports'; readTicket = reportTicket;
      params = operation === 'resolve' ? { id, decision, reason: byId('report-reason').value }
        : { kind: item.kind, releaseId: item.id, version: item.version, reason: byId('report-reason').value };
      title = item.kind + ' / ' + item.id + ' / ' + item.version + '\nReport ' + id;
      impact = operation === 'releaseWithdraw' ? 'Withdraw the reported version and stop public distribution; this action does not automatically handle the report or automatically roll back to an older version.'
        : (decision === 'handled' ? 'Mark the report as handled.' : 'Mark the report as dismissed.') + 'This will not withdraw the target version; the processing result and the original reason will be retained.';
    }
    if ((writes.get(target) || {}).requiresRead) return;
    try {
      offered = Object.freeze({ ...L.confirmation(operation, params, title, tickets.session, target, readTicket), view, id, impact });
      L.text(byId('confirm-title'), 'Confirm again' + (operation === 'rework' ? 'Fix and republish' : operation === 'withdraw' || operation === 'releaseWithdraw' ? 'Recall' : operation === 'resolve' ? 'Report handling' : decision === 'approve' ? 'Approve' : 'Reject submission'));
      L.text(byId('confirm-target'), offered.title); L.text(byId('confirm-impact'), offered.impact); L.text(byId('confirm-reason'), offered.params.reason);
      focusBeforeConfirmation = document.activeElement; byId('confirm').hidden = false; byId('confirm-cancel').focus();
    } catch (error) { notice('global-notice', errorText(error), true); }
  }
  async function confirmAction() {
    const command = offered;
    if (!L.canConfirm(command, tickets, displayedTarget(), !!mutation) || command && command.operation === 'review' &&
        command.params.decision === 'approve' && submissionDetail && submissionDetail.submission.preview && !publicImageReady) {
      closeConfirmation(); notice('global-notice', errorText({ code: 'console_confirmation_stale' }), true); return;
    }
    closeConfirmation(); mutation = command; const ticket = next('mutation', command.target);
    notice('global-notice', 'Submitting the confirmed operation...'); updateControls();
    let error = null, created = null;
    try {
      const value = await request(command.operation, command.params, 'mutation');
      try { L.writeResult(value, command); }
      catch (_) { throw { code: 'console_bad_response', unknown: true }; }
      if (command.operation === 'rework' && value && value.submission) created = value.submission.submissionId;
    } catch (caught) { error = caught; }
    if (!current(ticket, command.target) || mutation !== command) return;
    if (authFailure(error)) return;
    writes.set(command.target, L.writeState(command.target, error));
    if (error && error.unknown) {
      notice('global-notice', 'The result of this write request is unknown. Refresh the same object first to check its status; don\'t repeat the operation directly.\n' + errorText(error), true);
    } else {
      notice('global-notice', error ? errorText(error) : 'Server has confirmed the operation; refreshing this item...', !!error);
      if (command.operation === 'rework' && created) {
        byId('rework-version').value = ''; byId('rework-preview').value = '';
        await openSubmission(created, false, true);
      } else if (command.view === 'submissions') await openSubmission(command.id, false, true);
      else await openReport(command.id, true);
    }
    if (!current(ticket, command.target) || mutation !== command) return;
    mutation = null;
    if (!error || !error.unknown) notice('global-notice', writeNotice(command.target), !!error);
    if (command.view === 'submissions') renderSubmission(); else renderReport();
    updateControls();
  }
  L.text(byId('origin'), 'Current Worker:' + location.origin);
  byId('connect').addEventListener('click', connect);
  byId('admin-key').addEventListener('keydown', (event) => { if (event.key === 'Enter') { event.preventDefault(); connect(); } });
  byId('logout').addEventListener('click', () => logout());
  for (const view of views) {
    byId('tab-' + view).addEventListener('click', () => {
      if (mutation) return; showView(view);
      if (!pages[view].loaded && !pages[view].loading) return loadPage(view, null, [], filters(view));
    });
    byId(view + '-refresh').addEventListener('click', () => loadPage(view));
    byId(view + '-next').addEventListener('click', () => {
      const page = pages[view]; if (page.next && !page.loading) return loadPage(view, page.next, [...page.back, page.cursor]);
    });
    byId(view + '-prev').addEventListener('click', () => {
      const page = pages[view]; if (page.back.length && !page.loading) return loadPage(view, page.back[page.back.length - 1], page.back.slice(0, -1));
    });
  }
  for (const prefix of ['submission', 'report']) {
    for (const suffix of ['status', 'kind']) byId(prefix + '-' + suffix).addEventListener('change', () => loadPage(prefix + 's', null, [], filters(prefix + 's')));
  }
  byId('submission-refresh').addEventListener('click', () => { if (selectedSubmission) return openSubmission(selectedSubmission); });
  byId('files-more').addEventListener('click', () => { if (selectedSubmission) return openSubmission(selectedSubmission, true); });
  byId('preview-clear').addEventListener('click', clearPreview);
  byId('public-preview-retry').addEventListener('click', () => { if (selectedSubmission) return openPublicPreview(selectedSubmission); });
  byId('report-refresh').addEventListener('click', () => { if (selectedReport) return openReport(selectedReport); });
  byId('rework').addEventListener('click', () => offerAction('rework'));
  byId('approve').addEventListener('click', () => offerAction('review', 'approve'));
  byId('reject').addEventListener('click', () => offerAction('review', 'reject'));
  byId('withdraw').addEventListener('click', () => offerAction('withdraw'));
  byId('resolve-handled').addEventListener('click', () => offerAction('resolve', 'handled'));
  byId('resolve-dismissed').addEventListener('click', () => offerAction('resolve', 'dismissed'));
  byId('report-withdraw').addEventListener('click', () => offerAction('releaseWithdraw'));
  byId('confirm-cancel').addEventListener('click', closeConfirmation);
  byId('confirm-send').addEventListener('click', confirmAction);
  document.addEventListener('keydown', (event) => {
    if (byId('confirm').hidden) return;
    if (event.key === 'Escape') { event.preventDefault(); closeConfirmation(); }
    if (event.key === 'Tab') {
      event.preventDefault();
      (document.activeElement === byId('confirm-cancel') ? byId('confirm-send') : byId('confirm-cancel')).focus();
    }
  });
  window.addEventListener('pagehide', () => logout());
  updateControls();
})();
/* WORKSHOP_ADMIN_UI_END */
`;

export const WORKSHOP_ADMIN_HTML = String.raw`<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="referrer" content="no-referrer">
<title>Workshop moderation panel</title>
<style>
:root{font-family:system-ui,-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;color:#182230;background:#f3f5f8;line-height:1.55;color-scheme:light}
*{box-sizing:border-box}body{margin:0}main{max-width:760px;margin:auto;padding:20px 16px 48px}h1{font-size:1.65rem;margin:0 0 8px}h2{font-size:1.25rem;margin:0 0 14px}h3{font-size:1.05rem;margin:0 0 10px}p{margin:8px 0 14px}button,input,select,textarea{font:inherit}button{width:100%;min-height:48px;padding:11px 16px;border:1px solid #b8c3d1;border-radius:10px;background:#fff;color:#152238;cursor:pointer}button:disabled{cursor:default;opacity:.5}button.primary{background:#135dc0;color:#fff;border-color:#135dc0}button.danger{background:#ae2532;color:#fff;border-color:#ae2532}button:focus-visible,input:focus-visible,select:focus-visible,textarea:focus-visible{outline:3px solid #90b8f2;outline-offset:2px}
input,select,textarea{width:100%;min-height:48px;border:1px solid #aebac9;border-radius:8px;padding:10px;background:#fff;color:#182230}textarea{resize:vertical;min-height:108px}label{display:block;font-weight:600;margin:12px 0 6px}.card{background:#fff;border:1px solid #dce2ea;border-radius:14px;padding:16px;margin:16px 0}.muted{color:#526175;font-size:.93rem}.notice{border-left:4px solid #587ca8;background:#eef4fc;padding:12px;margin:12px 0;white-space:pre-wrap;overflow-wrap:anywhere}.error{border-left-color:#b52c3c;background:#fff1f2}.success{border-left-color:#2b795a;background:#edf8f2}.stack{display:flex;flex-direction:column;gap:10px}.tabs{display:flex;flex-direction:column;gap:8px;margin-top:16px}.tabs button[aria-pressed="true"]{background:#183e70;border-color:#183e70;color:#fff}.row{padding:14px 0;border-top:1px solid #e3e8ef}.row:first-child{border-top:0}.pair{margin:5px 0;white-space:pre-wrap;overflow-wrap:anywhere}.pair strong{font-weight:600}.badge{display:inline-block;border-radius:6px;background:#edf1f6;padding:3px 8px;margin-bottom:8px;font-size:.9rem}.path{white-space:pre-wrap;overflow-wrap:anywhere;display:block;font-family:ui-monospace,monospace}.files{list-style:none;margin:0;padding:0}.files li{border-top:1px solid #e3e8ef;padding:12px 0}.files button{margin-top:8px;width:100%}pre{white-space:pre-wrap;overflow-wrap:anywhere;background:#f5f7fa;border-radius:8px;padding:12px;font-size:.88rem;max-height:70vh;overflow:auto}.preview img{display:block;max-width:100%;max-height:65vh;margin:12px auto;object-fit:contain;background:repeating-conic-gradient(#f2f2f2 0 25%,#fff 0 50%) 0/20px 20px}.preview-caption{white-space:pre-wrap;overflow-wrap:anywhere}hr{border:0;border-top:1px solid #dce2ea;margin:20px 0}.confirm{position:fixed;inset:0;z-index:10;background:#18223088;display:flex;align-items:flex-end;justify-content:center;padding:12px}.confirm-panel{background:white;border-radius:16px;padding:20px;width:100%;max-width:720px;max-height:90vh;max-height:90dvh;overflow:auto}[hidden]{display:none!important}.spaced{margin-top:14px}summary{cursor:pointer;min-height:48px;padding:10px 0;font-weight:600}a{color:#135dc0}
</style>
</head>
<body><main>
<header><h1>Workshop moderation panel</h1><p class="muted">Review before publishing · Preview images only; scripts or models in submissions are not run</p><p id="origin" class="muted"></p></header>
<section id="auth" class="card" aria-labelledby="auth-title"><h2 id="auth-title">Enter admin key</h2>
<p class="muted">The key stays only in this tab's memory; it is not written to browser storage, the URL, or logs. Re-enter it after refreshing, closing, or signing out; switching to another app does not automatically sign you out.</p>
<label for="admin-key">Admin key</label><input id="admin-key" type="password" maxlength="4096" autocomplete="off" autocapitalize="off" spellcheck="false">
<button id="connect" class="primary spaced" type="button">Enter moderation panel</button><p id="auth-error" class="notice error" role="alert" hidden></p></section>
<section id="console" hidden>
<div class="card"><p class="muted">Currently using an admin-key identity; audit logs cannot distinguish individual people sharing this key.</p><button id="logout" type="button">Clear key and sign out</button>
<nav class="tabs" aria-label="Moderation panel section"><button id="tab-submissions" aria-pressed="true" type="button">Submission review</button><button id="tab-reports" aria-pressed="false" type="button">Report handling</button><button id="tab-audit" aria-pressed="false" type="button">Audit log</button></nav></div>
<p id="global-notice" class="notice" role="status" aria-live="polite" hidden></p>
<section id="view-submissions"><div class="card"><h2>Submission list</h2>
<label for="submission-status">Submission status</label><select id="submission-status"><option value="pending">Pending review</option><option value="approved">Approved</option><option value="rejected">Rejected</option><option value="withdrawn">Withdrawn</option><option value="draft">Not uploaded yet</option><option value="">All statuses</option></select>
<label for="submission-kind">Work type</label><select id="submission-kind"><option value="">All types</option><option value="pet">Pixel pet</option><option value="companion">Live2D companion</option><option value="theme">Theme pack</option></select>
<button id="submissions-refresh" class="spaced" type="button">Refresh current list</button><p id="submissions-status" class="notice" role="status" hidden></p><div id="submissions-rows"></div>
<div class="stack spaced"><button id="submissions-prev" type="button">Previous page</button><button id="submissions-next" type="button">Next page</button></div><p class="muted">20 per page, sorted by server identifier. Pagination is a live view and does not guarantee a cross-page snapshot.</p></div>
<section id="submission-detail" class="card" hidden><h2>Submission details</h2><button id="submission-refresh" type="button">Refresh this submission</button><p id="submission-status-text" class="notice" role="status" hidden></p><div id="submission-summary"></div>
<h3>Per-item validation</h3><div id="submission-checks"></div><p class="muted">Structural validation does not prove authorization, copyright, or model runtime behavior. Approval still requires manual judgment of metadata and licensing.</p>
<section id="public-preview" class="preview" hidden><h3>Public preview for this submission</h3><p id="public-preview-caption" class="preview-caption"></p><p id="public-preview-status" class="notice" role="status" hidden></p><img id="public-preview-image" alt="Preview image publicly shown after this submission is approved" decoding="async" hidden><button id="public-preview-retry" type="button" hidden>Reload this public preview</button></section>
<details><summary>Full metadata</summary><pre id="submission-metadata"></pre></details><h3 class="spaced">Files in package</h3><p id="files-status" class="muted"></p><ul id="submission-files" class="files"></ul><button id="files-more" type="button" hidden>Load more files</button>
<section id="preview" class="preview" hidden><h3>Image preview</h3><p id="preview-caption" class="preview-caption"></p><p id="preview-status" class="notice" role="status" hidden></p><img id="preview-image" alt="Static preview of images in the selected package" decoding="async" hidden><button id="preview-clear" type="button">Close preview</button></section>
<hr><label for="review-reason">Reason for action (required, entered verbatim into audit log)</label><textarea id="review-reason" rows="3" maxlength="4000" placeholder="Please enter the reason for approval, rejection, or withdrawal"></textarea>
<div class="stack spaced"><button id="approve" class="primary" type="button">Approve this submission</button><button id="reject" class="danger" type="button">Reject this submission</button><button id="withdraw" class="danger" type="button">Withdraw this submission</button></div><p class="muted">Withdrawal keeps the record. For a submission that has still not been approved when the server processes it, only that record is terminated; for an approved submission, all approved records of the same version are withdrawn, and it does not automatically roll back to an older version.</p>
<hr><h3>Fix and republish (admin)</h3>
<p class="muted">Use this submission's existing archive to generate a new record and publish it immediately, preserving the work identifier and original author. You can change the version number or add a preview image to the old package. Changing the work identifier requires the author to resubmit. Use the reason input above for the action reason.</p>
<label for="rework-version">New version number (leave blank to keep unchanged)</label><input id="rework-version" maxlength="80" autocomplete="off" spellcheck="false">
<label for="rework-preview">Preview PNG (optional, ≤512×512, ≤2 MiB; if not selected, it is generated automatically according to the package manifest)</label><input id="rework-preview" type="file" accept="image/png">
<div class="stack spaced"><button id="rework" type="button">Fix and republish</button></div></section></section>
<section id="view-reports" hidden><div class="card"><h2>Reports</h2><label for="report-status">Status</label><select id="report-status"><option value="open">Open</option><option value="resolved">Resolved</option><option value="">All statuses</option></select><label for="report-kind">Item type</label><select id="report-kind"><option value="">All types</option><option value="pet">Pixel pet</option><option value="companion">Live2D companion</option><option value="theme">Theme pack</option></select>
<button id="reports-refresh" class="spaced" type="button">Refresh report list</button><p id="reports-status" class="notice" role="status" hidden></p><div id="reports-rows"></div><div class="stack spaced"><button id="reports-prev" type="button">Previous page</button><button id="reports-next" type="button">Next page</button></div></div>
<section id="report-detail" class="card" hidden><h2>Report details</h2><button id="report-refresh" type="button">Refresh this report and target version</button><p id="report-status-text" class="notice" role="status" hidden></p><div id="report-content"></div>
<p class="notice">Marking a report as resolved does not automatically unpublish it. Withdrawing a version is a separate operation that requires confirmation.</p><label for="report-reason">Reason for resolving or withdrawing (required)</label><textarea id="report-reason" rows="3" maxlength="4000"></textarea><div class="stack spaced"><button id="resolve-handled" class="primary" type="button">Mark as resolved</button><button id="resolve-dismissed" type="button">Mark as dismissed</button><button id="report-withdraw" class="danger" type="button">Withdraw reported version</button></div></section></section>
<section id="view-audit" hidden><div class="card"><h2>Audit log (read-only)</h2><p class="muted">Shows the subject, UTC time, object, and action in each record. admin indicates the holder of an admin key and does not represent a distinguishable named administrator.</p><button id="audit-refresh" type="button">Refresh audit log</button><p id="audit-status" class="notice" role="status" hidden></p><div id="audit-rows"></div><div class="stack spaced"><button id="audit-prev" type="button">Previous page</button><button id="audit-next" type="button">Next page</button></div></div></section>
</section>
<noscript><p class="notice error">The moderation console requires JavaScript to be enabled in the browser. The page itself does not contain submission data.</p></noscript>
</main>
<section id="confirm" class="confirm" role="dialog" aria-modal="true" aria-labelledby="confirm-title" hidden><div class="confirm-panel"><h2 id="confirm-title">Confirm again</h2><p id="confirm-target" class="pair"></p><p id="confirm-impact" class="notice"></p><h3>Reason to be recorded</h3><pre id="confirm-reason"></pre><div class="stack"><button id="confirm-send" class="danger" type="button">Confirm action</button><button id="confirm-cancel" type="button">Go back without executing</button></div></div></section>
<script>${WORKSHOP_ADMIN_SCRIPT}</script>
</body></html>`;
