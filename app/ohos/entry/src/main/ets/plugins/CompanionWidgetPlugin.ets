// Data backend for the companion desktop widget (FormAbility & profile registration live separately).
import common from '@ohos.app.ability.common';
import { FlutterPlugin, FlutterPluginBinding, MethodCall, MethodCallHandler, MethodChannel, MethodResult } from '@ohos/flutter_ohos';
import { WidgetValue, WidgetValues, widgetPatch } from '../companion/CompanionWidgetData';
import { CompanionWidgetStore } from '../companion/CompanionWidgetStore';
import { publishCompanionWidgets } from '../companion/CompanionWidgetForms';

export default class CompanionWidgetPlugin implements FlutterPlugin, MethodCallHandler {
  private channel?: MethodChannel;
  private context?: common.ApplicationContext;
  private pending: Set<MethodResult> = new Set<MethodResult>();

  getUniqueClassName(): string { return 'DshCompanionWidgetPlugin'; }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.context = binding.getApplicationContext().getApplicationContext();
    this.channel = new MethodChannel(binding.getBinaryMessenger(), 'dsh/companion_widget');
    this.channel.setMethodCallHandler(this);
  }

  onDetachedFromEngine(_binding: FlutterPluginBinding): void {
    this.channel?.setMethodCallHandler(null);
    this.channel = undefined;
    this.context = undefined;
    this.pending.forEach((result: MethodResult): void => {
      try { result.error('ohos_widget_detached', 'Card data channel closed.', null); } catch (_error) { /* Engine gone. */ }
    });
    this.pending.clear();
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    if (call.method !== 'update') { result.notImplemented(); return; }
    let patch: Map<string, WidgetValue> | undefined;
    try { patch = widgetPatch(call.args); }
    catch (_error) { result.error('ohos_widget_invalid', 'Invalid companion card data.', null); return; }
    if (patch === undefined) { result.success(null); return; }
    const context: common.ApplicationContext | undefined = this.context;
    if (!context) { result.error('ohos_widget_detached', 'Card data channel closed.', null); return; }
    const bound: boolean = patch.has('memoryArchiveId');
    this.pending.add(result);
    CompanionWidgetStore.at(context.filesDir).transact(patch, (values: WidgetValues): Promise<void> =>
      publishCompanionWidgets(context.applicationInfo.name, values)).then((accepted: boolean): void => {
      // Legacy, unbound updates keep their original success response.
      if (this.pending.delete(result)) result.success(accepted && !bound ? null : accepted);
    }, (): void => {
      if (this.pending.delete(result)) result.error('ohos_widget_update', 'Failed to save or refresh companion card data.', null);
    });
  }
}
