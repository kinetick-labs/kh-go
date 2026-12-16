// HMS ShareKit outbound share bridge (compiled via --hms-stubs; verify on device).
import type { systemShare } from '@kit.ShareKit';
import { ShareKit, loadShareKit } from './HmsKits';
import fileUri from '@ohos.file.fileuri';
import display from '@ohos.display';
import {
  AbilityAware, AbilityPluginBinding, FlutterPlugin, FlutterPluginBinding,
  MethodCall, MethodChannel, MethodResult
} from '@ohos/flutter_ohos';
import { HmsShareInbox } from './HmsShareInbox';
import { HmsShareStorage, ShareBatch } from './HmsShareStorage';
import {
  ShareError, ShareRequest, SHARE_UNAVAILABLE, SHARE_METADATA_BUDGET,
  parseShareRequest, outgoingUtd, safeShareName, utf8Size
} from './HmsSharePolicy';

class ShareLease {
  plugin: HmsSharePlugin;
  engine: FlutterPluginBinding;
  ability: AbilityPluginBinding;
  result: MethodResult;
  storage: HmsShareStorage;
  batch?: ShareBatch;
  controller?: systemShare.ShareController;
  dismiss?: () => void;
  completed?: (result: systemShare.ShareOperationResult) => void;
  valid: boolean = true;
  replied: boolean = false;
  showing: boolean = false;
  closed: boolean = false;
  constructor(plugin: HmsSharePlugin, engine: FlutterPluginBinding, ability: AbilityPluginBinding,
    result: MethodResult, storage: HmsShareStorage) {
    this.plugin = plugin; this.engine = engine; this.ability = ability; this.result = result; this.storage = storage;
  }

  reply(value: string): void {
    if (this.replied) return;
    this.replied = true;
    try { this.result.success(this.valid ? value : SHARE_UNAVAILABLE); }
    catch (_error) { /* Flutter transport has been retired; the physical lease must still be closed out. */ }
  }

  error(error: Error): void {
    if (this.replied) return;
    this.replied = true;
    try {
      if (!this.valid) this.result.success(SHARE_UNAVAILABLE);
      else if (error instanceof ShareError) this.result.error(error.code, error.message, null);
      else this.result.error('share_failed', 'System sharing did not complete. Try again.', null);
    } catch (_error) { /* Do not redeliver an old transport that has already been tried. */ }
  }
}

// Preserve the physical panel lease across plugin instances within the same Ark module; don't treat logical cancellation as panel closure.
let activeShare: ShareLease | undefined;

export default class HmsSharePlugin implements FlutterPlugin, AbilityAware {
  private engine?: FlutterPluginBinding;
  private ability?: AbilityPluginBinding;
  private outgoing?: MethodChannel;
  private incoming?: MethodChannel;

  getUniqueClassName(): string { return 'DshHmsSharePlugin'; }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    if (this.engine) this.onDetachedFromEngine(this.engine);
    if (activeShare && (activeShare.plugin !== this || activeShare.engine !== binding)) {
      activeShare.valid = false; activeShare.reply(SHARE_UNAVAILABLE);
    }
    this.engine = binding; this.ability = undefined;
    this.outgoing = new MethodChannel(binding.getBinaryMessenger(), 'dev.fluttercommunity.plus/share');
    this.incoming = new MethodChannel(binding.getBinaryMessenger(), 'dsh/share');
    HmsShareInbox.attach(binding, this.incoming);
    this.outgoing.setMethodCallHandler({ onMethodCall: (call: MethodCall, result: MethodResult): void => {
      if (this.engine !== binding) { result.success(SHARE_UNAVAILABLE); return; }
      if (call.method !== 'share') { result.notImplemented(); return; }
      this.share(call, result);
    } });
    this.incoming.setMethodCallHandler({ onMethodCall: (call: MethodCall, result: MethodResult): void => {
      if (call.method !== 'ready' && call.method !== 'consumed') { result.notImplemented(); return; }
      if (this.engine !== binding) { result.success(false); return; }
      if (call.method === 'ready') {
        HmsShareInbox.ready(binding, (ready: boolean): void => result.success(ready));
      } else {
        HmsShareInbox.consumed(binding, call.argument('shareId')).then((consumed: boolean): void => {
          try { result.success(consumed); } catch (_error) { /* Retired transport does not undo consumption. */ }
        }).catch((_error: Error): void => {
          try { result.error('share_failed', 'Share cache cleanup didn\'t finish.', null); } catch (_replyError) { /* Engine retired. */ }
        });
      }
    } });
  }

  onDetachedFromEngine(binding: FlutterPluginBinding): void {
    if (this.engine !== binding) return;
    this.onDetachedFromAbility();
    HmsShareInbox.detach(binding);
    this.outgoing?.setMethodCallHandler(null); this.incoming?.setMethodCallHandler(null);
    this.outgoing = undefined; this.incoming = undefined; this.engine = undefined;
  }

  onAttachedToAbility(binding: AbilityPluginBinding): void {
    if (this.ability !== binding) this.onDetachedFromAbility();
    this.ability = binding;
  }

  onDetachedFromAbility(): void {
    this.ability = undefined;
    const lease = activeShare;
    if (lease?.plugin === this) {
      lease.valid = false; lease.reply(SHARE_UNAVAILABLE);
      // preparing is released after the actual IO settles; showing must wait for dismiss or an explicit failure of show.
    }
  }

  private share(call: MethodCall, result: MethodResult): void {
    try {
      const request = parseShareRequest(call.args);
      if (!canIUse('SystemCapability.Collaboration.SystemShare')) throw new ShareError('unsupported', 'System sharing is unavailable on this device.');
      if (!this.engine || !this.ability) throw new ShareError('no_ability', 'Please return to the app window before sharing.');
      if (activeShare) throw new ShareError('busy', 'A share operation is already in progress; please close the system share window first.');
      const lease = new ShareLease(this, this.engine, this.ability, result, new HmsShareStorage(this.engine.getApplicationContext()));
      activeShare = lease;
      this.prepare(lease, request).catch(async (error: Error): Promise<void> => {
        lease.error(error);
        if (lease.batch && !lease.showing) await lease.storage.discard(lease.batch);
        this.close(lease);
      });
    } catch (error) {
      if (error instanceof ShareError) result.error(error.code, error.message, null);
      else result.error('share_failed', 'System sharing did not complete. Try again.', null);
    }
  }

  private check(lease: ShareLease): void {
    if (!lease.valid || lease.closed || activeShare !== lease || this.engine !== lease.engine || this.ability !== lease.ability) {
      throw new ShareError('cancelled', 'Share window is no longer valid.');
    }
  }

  private async prepare(lease: ShareLease, request: ShareRequest): Promise<void> {
    let kit: ShareKit;
    try { kit = await loadShareKit(); }
    catch (_) { throw new ShareError('unsupported', 'System sharing is unavailable on this device.'); }
    this.check(lease);
    lease.batch = await lease.storage.outgoing(request, lease.ability.getAbility().context, (): void => this.check(lease));
    this.check(lease);
    const records: systemShare.SharedRecord[] = [];
    if (lease.batch) {
      for (let i = 0; i < lease.batch.paths.length; i++) {
        const record: systemShare.SharedRecord = {
          utd: outgoingUtd(request.paths[i], request.mimes[i]),
          uri: fileUri.getUriFromPath(lease.batch.paths[i]),
          title: i === 0 && (request.title || request.subject) ? request.title || request.subject : safeShareName(request.paths[i])
        };
        // HMS's mixed text+file support is undetermined; do not put plain text into BATCH. Whether the target shows description is pending verification on a real device.
        if (i === 0 && request.text) record.description = request.text;
        records.push(record);
      }
    } else {
      records.push({ utd: request.link ? 'general.hyperlink' : 'general.plain-text', content: request.text,
        title: request.title || request.subject || undefined });
    }
    // The local budget leaves room for Want overhead; the platform's final 200KB decision is still handled by show's error return.
    if (utf8Size(JSON.stringify(records)) > SHARE_METADATA_BUDGET) throw new ShareError('too_large', 'Share description is too long; reduce items or text.');
    const data = kit.createData(records[0]);
    for (let i = 1; i < records.length; i++) data.addRecord(records[i]);
    const controller = kit.createController(data);
    lease.controller = controller;
    lease.dismiss = (): void => {
      if (lease.closed) return;
      // The docs do not guarantee the completed/dismiss order; without seen evidence of success, report only unavailable.
      lease.reply(SHARE_UNAVAILABLE); this.close(lease);
    };
    lease.completed = (value: systemShare.ShareOperationResult): void => {
      if (lease.closed) return;
      const name = value?.targetAbilityInfo?.name;
      lease.reply(typeof name === 'string' && name.length > 0 && name.length <= 1024 ? name : SHARE_UNAVAILABLE);
      // Success events only settle the Dart reply; the dismiss listener and physical panel lease are still retained.
    };
    controller.on('dismiss', lease.dismiss);
    controller.on('shareCompleted', lease.completed);
    const options: systemShare.ShareControllerOptions = {
      selectionMode: records.length > 1 ? kit.batch : kit.single,
      previewMode: kit.preview
    };
    if (request.origin) {
      const density = display.getDefaultDisplaySync().densityPixels;
      if (!(density > 0) || !Number.isFinite(density)) throw new ShareError('share_failed', 'Unable to read the display scale of the share window.');
      options.anchor = { windowOffset: { x: request.origin[0] * density, y: request.origin[1] * density },
        size: { width: request.origin[2] * density, height: request.origin[3] * density } };
    }
    this.check(lease);
    lease.showing = true;
    // show resolve has no user results and doesn't prove the panel closed; only handle explicit rejects.
    await controller.show(lease.ability.getAbility().context, options);
  }

  private close(lease: ShareLease): void {
    if (lease.closed) return;
    lease.closed = true;
    if (lease.dismiss) { try { lease.controller?.off('dismiss', lease.dismiss); } catch (_error) { /* SDK teardown. */ } }
    if (lease.completed) { try { lease.controller?.off('shareCompleted', lease.completed); } catch (_error) { /* SDK teardown. */ } }
    if (lease.batch) lease.storage.release(lease.batch);
    if (activeShare === lease) activeShare = undefined;
  }
}
