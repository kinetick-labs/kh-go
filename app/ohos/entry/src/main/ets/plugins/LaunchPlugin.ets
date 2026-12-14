// Default animation of the launch screen (app/lib/launch/launch_state.dart). The first frame must draw the system launch screen exactly as it is:
// module.json5's startWindowIcon is centered at actual size (launch-page-config.md), and the background color is
// startWindowBackground. The system splash fades out by itself (200 ms); there is no Android 12+ handoff. The icon is always this one,
// The system can't change the launch screen icon; selecting an alternate icon doesn't help. Custom splash screens are hidden on HarmonyOS.
// start_icon is 648 px (tile 540 px): the system draws at actual pixels, about 160 vp on a 3.375x phone, and the Android splash's
// same size as 160 dp; the original 192 px was only about 47 vp on HBN-AL00.
import deviceInfo from '@ohos.deviceInfo';
import hilog from '@ohos.hilog';
import image from '@ohos.multimedia.image';
import resourceManager from '@ohos.resourceManager';
import {
  Any, FlutterPlugin, FlutterPluginBinding, MethodCall, MethodCallHandler, MethodChannel, MethodResult
} from '@ohos/flutter_ohos';
import { nativeHostState } from '../runtime/NativeHost';

function inactive(): Map<string, Any> {
  const reply: Map<string, Any> = new Map<string, Any>();
  reply.set('active', false);
  return reply;
}

export default class LaunchPlugin implements FlutterPlugin, MethodCallHandler {
  private channel?: MethodChannel;
  private manager?: resourceManager.ResourceManager;
  private readonly wait: number;

  // main() waits for begin's answer before drawing the first frame: if the icon can't be read, better to have no splash screen.
  constructor(wait: number = 600) { this.wait = wait; }

  getUniqueClassName(): string { return 'DshLaunchPlugin'; }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.manager = binding.getApplicationContext().resourceManager;
    this.channel = new MethodChannel(binding.getBinaryMessenger(), 'dsh/launch');
    this.channel.setMethodCallHandler(this);
  }

  onDetachedFromEngine(_binding: FlutterPluginBinding): void {
    this.channel?.setMethodCallHandler(null);
    this.channel = undefined;
    this.manager = undefined;
  }

  private async describe(manager: resourceManager.ResourceManager): Promise<Map<string, Any>> {
    const encoded: Uint8Array = await manager.getMediaByName('start_icon');
    const source = image.createImageSource(encoded.buffer.slice(encoded.byteOffset, encoded.byteOffset + encoded.byteLength));
    try {
      const map = await source.createPixelMap({ desiredPixelFormat: image.PixelMapFormat.RGBA_8888 });
      try {
        const size = (await map.getImageInfo()).size;
        const pixels = new ArrayBuffer(map.getPixelBytesNumber());
        if (size.width !== size.height || pixels.byteLength !== size.width * size.height * 4) return inactive();
        await map.readPixelsToBuffer(pixels);
        const background = (manager.getColorByNameSync('start_window_background') | 0xFF000000) >>> 0;
        const reply: Map<string, Any> = new Map<string, Any>();
        reply.set('active', true);
        reply.set('sdk', deviceInfo.sdkApiVersion);
        reply.set('systemSplash', false);
        reply.set('systemIcon', true);
        reply.set('iconPx', size.width);
        reply.set('icon', new Uint8Array(pixels));
        reply.set('background', background);
        reply.set('backgroundBottom', background);
        reply.set('dark', manager.getConfigurationSync().colorMode === resourceManager.ColorMode.DARK);
        // The engine and app are in the same process, started by Dart; the only case where one is already running is when the process survived the previous window. When auto-start is off
        // The animation also plays to the end (at most 1.36 s) before collapsing; that setting can't be read here.
        reply.set('coldEngine', nativeHostState().phase !== 'running');
        // The app's own first ~0.7 s stalls frames here; the motion waits for it (launch_state.dart).
        reply.set('motionAfterReady', true);
        return reply;
      } finally { await map.release(); }
    } finally { await source.release(); }
  }

  private answer(result: MethodResult): void {
    const manager = this.manager;
    let answered = false;
    const reply = (value: Map<string, Any>): void => {
      if (answered) return;
      answered = true;
      result.success(value);
    };
    setTimeout((): void => reply(inactive()), this.wait);
    if (!manager) { reply(inactive()); return; }
    this.describe(manager).then(reply).catch((): void => reply(inactive()));
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    // The launch screen's steps (Android logs the same marks), to see on a phone where it waits.
    const mark: Any = call.method === 'mark' ? call.argument('name') : call.method;
    hilog.info(0x3F00, 'DshLaunch', '%{public}s', typeof mark === 'string' ? mark : call.method);
    switch (call.method) {
      case 'begin':
      case 'snapshot':
        this.answer(result);
        return;
      case 'reveal':
        result.success(false);
        return;
      case 'mark':
      case 'done':
        result.success(null);
        return;
      default: result.notImplemented();
    }
  }
}
