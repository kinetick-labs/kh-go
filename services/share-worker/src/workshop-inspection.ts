import { PET_LIMITS } from './generated/workshop-data';
import { WorkshopArchive } from './workshop-archive';
import { encoder, requireWorkshop as need, WorkshopError, type SubmissionMeta } from './workshop-common';
import { isPreviewImage, previewImage, type PreviewInfo } from './workshop-image';
import { validatePack, VALIDATOR_VERSION, type PackSummary } from './workshop-pack';

const FILE_PAGE_BYTES = 512 * 1024;
export interface InspectionCheck { level: 'pass' | 'error' | 'info'; code: string; message: string }
export interface InspectionFile {
  index: number; path: string; size: number; compressedSize: number;
  preview: (PreviewInfo & { url: string }) | null;
  previewIssue: { code: string; message: string } | null;
}
export interface Inspection {
  status: 'valid' | 'invalid' | 'not_uploaded'; validator: string; summary?: PackSummary;
  checks: InspectionCheck[]; files: InspectionFile[]; nextFileCursor: string | null;
}
function previewIssue(error: WorkshopError): { code: string; message: string } {
  const messages: Record<string, string> = {
    preview_size: 'Image file must be non-empty and no larger than 8MiB.',
    preview_dimensions: 'Images must be within 4096×4096 per side, and width×height×4 must not exceed 16MiB.',
    preview_format: 'The image structure, size declaration, or end-of-file position does not meet preview rules.',
    preview_unsupported: 'This image encoding or extension is not supported for preview in the review console.',
    preview_animated: 'The review console does not preview animated images.',
    png_animated: 'The review console does not preview animated images.',
  };
  return { code: `workshop_${error.code}`, message: messages[error.code] ??
    (error.code.startsWith('png_') || error.code.startsWith('zlib_') || error.code.startsWith('inflate_') ? 'PNG full verification did not pass.' : 'Image member read or validation failed.') };
}
export function emptyInspection(): Inspection {
  return { status: 'not_uploaded', validator: VALIDATOR_VERSION, checks: [
    { level: 'info', code: 'archive_not_uploaded', message: 'This submission has not uploaded a verified package yet.' },
  ], files: [], nextFileCursor: null };
}
export function inspectionPage(url: URL): { cursor: number; limit: number } {
  const cursor = url.searchParams.get('filesCursor') ?? '0', limit = url.searchParams.get('filesLimit') ?? '50';
  need(/^(?:0|[1-9][0-9]{0,3})$/.test(cursor) && Number(cursor) <= 1000, 'bad_file_cursor');
  need(/^[1-9][0-9]{0,2}$/.test(limit) && Number(limit) <= 100, 'bad_limit');
  return { cursor: Number(cursor), limit: Number(limit) };
}
export function sortedFiles(zip: WorkshopArchive) {
  return [...zip.files.values()].sort((a, b) => a.name < b.name ? -1 : a.name > b.name ? 1 : 0);
}
export function inspectPack(bytes: Uint8Array, meta: SubmissionMeta, sid: string, maxMocVersion: number, page: { cursor: number; limit: number }): Inspection {
  const result: Inspection = { status: 'valid', validator: VALIDATOR_VERSION, checks: [], files: [], nextFileCursor: null };
  // Do not keep an archive index or authority envelope alive during the full
  // package validator. That validator already releases member buffers in turn.
  try {
    result.summary = validatePack(bytes, meta, maxMocVersion);
    result.checks.push({ level: 'pass', code: 'package_validation_passed', message: 'The current full-package verifier review passed; see the summary for the verifier ID and result.' });
  } catch (error) {
    if (!(error instanceof WorkshopError) || error.status >= 500) throw error;
    result.status = 'invalid'; result.checks.push({ level: 'error', code: `workshop_${error.code}`, message: 'Full package review stopped at this error; this is not a list of all potential issues.' });
  }
  result.checks.push(
    { level: 'info', code: 'preview_validation_scope', message: 'PNG is validated pixel by pixel; JPEG/WebP only check constrained structure and dimensions and may still fail to decode in the browser. Previewing does not change whether the package passes validation.' },
    { level: 'info', code: 'manual_review_required', message: 'Licenses, sources, and content require manual review; a passing MOC version header does not prove Core consistency or how it displays on a device. This page does not execute scripts or models.' },
  );
  let zip: WorkshopArchive;
  try { zip = new WorkshopArchive(bytes, 1000); }
  catch (error) {
    if (!(error instanceof WorkshopError) || error.status >= 500) throw error;
    result.status = 'invalid';
    if (!result.checks.some(check => check.code === `workshop_${error.code}`)) result.checks.push({ level: 'error', code: `workshop_${error.code}`, message: 'Unable to safely read the ZIP file manifest.' });
    return result;
  }
  const members = sortedFiles(zip); need(page.cursor <= members.length, 'bad_file_cursor');
  let totalBytes = 2, next = page.cursor;
  for (; next < members.length && result.files.length < page.limit; next++) {
    const member = members[next]!;
    const item: InspectionFile = { index: next, path: member.name, size: member.size, compressedSize: member.packed, preview: null, previewIssue: null };
    if (isPreviewImage(member.name)) {
      try {
        need(member.size > 0 && member.size <= PET_LIMITS.sheetBytes, 'preview_size');
        const info = previewImage(zip.read(member.name, PET_LIMITS.sheetBytes), member.name);
        item.preview = { ...info, url: `/api/workshop/v1/admin/submissions/${sid}/preview?file=${next}` };
      } catch (error) {
        if (!(error instanceof WorkshopError) || error.status >= 500) throw error;
        item.previewIssue = previewIssue(error);
      }
    }
    const size = encoder.encode(JSON.stringify(item)).length + (result.files.length ? 1 : 0);
    if (totalBytes + size > FILE_PAGE_BYTES) {
      // ZIP name length is uint16; even control-character JSON escaping keeps
      // one row below this cap. Do not silently truncate a path or skip a row.
      need(result.files.length > 0, 'inspection_page_size', 503); break;
    }
    result.files.push(item); totalBytes += size;
  }
  result.nextFileCursor = next < members.length ? String(next) : null;
  return result;
}
export function readPreview(bytes: Uint8Array, index: string | null): { bytes: Uint8Array; info: PreviewInfo } {
  need(index !== null && /^(?:0|[1-9][0-9]{0,2})$/.test(index), 'bad_file_cursor');
  const zip = new WorkshopArchive(bytes, 1000), member = sortedFiles(zip)[Number(index)];
  need(member, 'not_found', 404); need(isPreviewImage(member.name), 'preview_unsupported');
  need(member.size > 0 && member.size <= PET_LIMITS.sheetBytes, 'preview_size');
  const data = zip.read(member.name, PET_LIMITS.sheetBytes), info = previewImage(data, member.name);
  return { bytes: data, info };
}
