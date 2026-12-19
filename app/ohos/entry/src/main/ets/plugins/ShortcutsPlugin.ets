// Home screen shortcuts. The entry is the static declaration in resources/base/profile/shortcuts_config.json; after a tap, the system takes
// dshShortcut launches EntryAbility with parameters; the Dart protocol is the same as Android ShortcutsPlugin.
import AbilityConstant from '@ohos.app.ability.AbilityConstant';
import Want from '@ohos.app.ability.Want';
import {
  Any, FlutterPlugin, FlutterPluginBinding, MethodCall, MethodCallHandler, MethodChannel, MethodResult
} from '@ohos/flutter_ohos';

export default class ShortcutsPlugin implements FlutterPlugin, MethodCallHandler {
  private static pending: Map<string, Any>[] = [];
  private static receiver?: ShortcutsPlugin;
  private channel?: MethodChannel;
  private ready: boolean = false;

  getUniqueClassName(): string { return 'DshShortcutsPlugin'; }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    ShortcutsPlugin.receiver = this;
    this.channel = new MethodChannel(binding.getBinaryMessenger(), 'dsh/shortcuts');
    this.channel.setMethodCallHandler(this);
  }

  onDetachedFromEngine(_binding: FlutterPluginBinding): void {
    this.ready = false;
    if (ShortcutsPlugin.receiver === this) ShortcutsPlugin.receiver = undefined;
    this.channel?.setMethodCallHandler(null);
    this.channel = undefined;
  }

  // Called by EntryAbility's onCreate and onNewWant, so each tap reaches here only once. The launch reason is only in
  // In LaunchParam, UIAbility is not retained; the plugin cannot get it when attaching itself.
  static receive(want: Want, launch: AbilityConstant.LaunchParam): boolean {
    const kind: Any = want.parameters?.['dshShortcut'];
    if (kind !== 'new' && kind !== 'voice') return false;
    const event: Map<string, Any> = new Map<string, Any>();
    // EntryAbility is exported, so any app can launch it with this parameter. Only system apps can set the reason string; only the launcher can
    // Open the microphone directly (Android uses EntryActivity's token to prevent the same thing); other sources only open a new conversation.
    event.set('kind', launch.launchReasonMessage === 'ReasonMessage_DesktopShortcut' ? kind : 'new');
    ShortcutsPlugin.pending.push(event);
    ShortcutsPlugin.flush();
    return true;
  }

  private static flush(): void {
    const receiver = ShortcutsPlugin.receiver;
    if (!receiver?.ready || !receiver.channel) return;
    while (ShortcutsPlugin.pending.length > 0) {
      receiver.channel.invokeMethod('entry', ShortcutsPlugin.pending.shift()!);
    }
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    switch (call.method) {
      case 'ready':
        this.ready = true;
        result.success(true);
        ShortcutsPlugin.flush();
        return;
      case 'setRecent':
        // The public shortcutManager only supports showing/hiding and querying; it cannot publish dynamic shortcuts, so there is nowhere to put recent conversations.
        // Responds success without doing anything: false means rate-limited; Dart retries on the next change.
        result.success(true);
        return;
      default: result.notImplemented();
    }
  }
}
