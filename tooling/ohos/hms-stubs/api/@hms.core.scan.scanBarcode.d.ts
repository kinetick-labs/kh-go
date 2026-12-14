// Unofficial; only for checking caller logic. Source: Huawei developer docs scanBarcode (default UI barcode scan); ultimately subject to compilation against the real HMS SDK.
// NONOFFICIAL stub: only startScanForResult (Promise form) and the fields the caller uses.
import common from '@ohos.app.ability.common';
import scanCore from './@hms.core.scan.scanCore';
declare namespace scanBarcode {
  interface ScanOptions { scanTypes?: Array<scanCore.ScanType>; enableMultiMode?: boolean; enableAlbum?: boolean; }
  interface ScanResult { scanType: scanCore.ScanType; originalValue: string; }
  function startScanForResult(context: common.Context, options?: ScanOptions): Promise<ScanResult>;
}

export default scanBarcode;
