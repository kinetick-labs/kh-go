// Bare Live2D WebView stage for Tavern visual novel mode (`assets/live2d/`).

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../performance/performance_state.dart';
import '../../tavern/live2d_pack.dart';
import '../../tavern/live2d_server.dart';
import '../plugins/islands/island_platform.dart';
import '../web/web_view_guard.dart';

const _bigTextureFromBytes = 5 * 1024 * 1024 * 1024;
const _lowMemoryBytes = 3 * 1024 * 1024 * 1024;

class Live2dStageController {
  Live2dStageController({this.sink});

  final void Function(String type, Map<String, Object?> args)? sink;
  WebViewController? _web;
  bool _ready = false;

  void command(String type, [Map<String, Object?> args = const {}]) {
    sink?.call(type, args);
    final web = _web;
    if (web == null || !_ready) return;
    unawaited(web.runJavaScript('stage.command(${jsonEncode({'type': type, ...args})})').catchError((Object _) {}));
  }
}

class Live2dStageEvents {
  const Live2dStageEvents({required this.onReady, required this.onFailed});

  final VoidCallback onReady;
  final ValueChanged<String> onFailed;
}

class Live2dStage extends StatefulWidget {
  const Live2dStage({
    super.key,
    required this.store,
    required this.controller,
    required this.events,
  });

  final Live2dPackStore store;
  final Live2dStageController controller;
  final Live2dStageEvents events;

  @override
  State<Live2dStage> createState() => _Live2dStageState();
}

class _Live2dStageState extends State<Live2dStage> with WidgetsBindingObserver {
  static const _readyTimeout = Duration(seconds: 40);

  Live2dServer? _server;
  WebViewController? _web;
  int? _webId;
  StreamSubscription<IslandPlatformEvent>? _platformEvents;
  void Function()? _unhook;
  int _generation = 0;
  Timer? _timeout;
  AppLifecycleState? _lifecycle;
  bool _routeVisible = true;
  bool? _appliedPause;
  bool _nativePaused = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = WidgetsBinding.instance.lifecycleState;
    WidgetsBinding.instance.addObserver(this);
    _platformEvents = IslandPlatform.instance.events.listen((event) {
      if (event is IslandRendererGone && _webId != null) unawaited(_retire('renderer gone'));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_start());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeVisible = TickerMode.valuesOf(context).enabled;
    _syncVisibility();
  }

  bool get _lifecycleHidden => switch (_lifecycle) {
    AppLifecycleState.hidden || AppLifecycleState.paused || AppLifecycleState.detached => true,
    _ => false,
  };

  void _syncVisibility() {
    if (!widget.controller._ready) return;
    final pause = !_routeVisible || (_lifecycle != null && _lifecycle != AppLifecycleState.resumed);
    final nativePause = !_routeVisible || _lifecycleHidden;
    if (!nativePause) _setNativePaused(false);
    if (_appliedPause != pause) {
      _appliedPause = pause;
      widget.controller.command(pause ? 'pause' : 'resume');
    }
    if (nativePause) _setNativePaused(true);
  }

  void _setNativePaused(bool paused) {
    if (_nativePaused == paused) return;
    final id = _webId;
    if (id == null) return;
    _nativePaused = paused;
    unawaited(paused ? IslandPlatform.instance.pause(id) : IslandPlatform.instance.resume(id));
  }

  Future<void> _start() async {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    var lightweight = false;
    try {
      lightweight = ProviderScope.containerOf(context, listen: false).read(performanceDefaultsProvider).lightweight;
    } on StateError {
      // Widget may be mounted outside a ProviderScope in tests.
    }
    final generation = _generation;
    bool stale() => generation != _generation;
    _unhook = widget.store.beforeChanges(() => _retire('pack changed'));
    try {
      final server = await Live2dServer.start(rootBundle, widget.store.pack);
      if (stale()) {
        await server.close();
        return;
      }
      _server = server;
      final device = await IslandPlatform.instance.device();
      if (stale()) return;
      final ios = defaultTargetPlatform == TargetPlatform.iOS;
      final totalMem = device.totalMem;
      final small = totalMem > 0 ? totalMem < _bigTextureFromBytes : ios;
      final lowMemory = totalMem <= 0 || totalMem <= _lowMemoryBytes;
      final low = lightweight || device.lowRam;
      final lowGpu = (ios && lowMemory) || low;
      final query = <String, String>{
        if (small || low) 'maxTexture': ios && lowMemory ? '1024' : '2048',
        if (ios || low) 'antialias': '0',
        if (lowGpu) ...{'dpr': '1.5', 'gpuBudget': 'low'},
        if (reduceMotion) 'reduceMotion': '1',
        'bare': '1',
      };
      final page = server.pageUrl(query: query);
      final web = WebViewController(onPermissionRequest: (request) => unawaited(request.deny()));
      final android = defaultTargetPlatform == TargetPlatform.android;
      await web.setJavaScriptMode(JavaScriptMode.unrestricted);
      await web.setBackgroundColor(const Color(0x00000000));
      await web.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) =>
              server.ownsUrl(request.url) ? NavigationDecision.navigate : NavigationDecision.prevent,
          onWebResourceError: (error) {
            if (generation == _generation && (error.isForMainFrame ?? false)) _fail('load ${error.errorCode}');
          },
        ),
      );
      await web.addJavaScriptChannel(
        'DshCompanion',
        onMessageReceived: (m) {
          if (generation == _generation) _onMessage(m.message);
        },
      );
      if (stale()) return;
      final id = android ? WebViewGuard.identifierOf(web) : null;
      if (id != null) {
        final guarded = await IslandPlatform.instance.attach(id, dark: false, textZoom: 100);
        if (stale()) {
          unawaited(IslandPlatform.instance.destroy(id));
          return;
        }
        if (!guarded) {
          _fail('guard');
          return;
        }
        _webId = id;
      }
      setState(() {
        _web = web;
        widget.controller._web = web;
      });
      _timeout = Timer(_readyTimeout, () => _fail('timeout'));
      await web.loadRequest(page);
    } on Object catch (error) {
      if (generation == _generation) _fail('$error');
    }
  }

  Future<void> _retire(String why) async {
    if (mounted) {
      _generation++;
      _timeout?.cancel();
      widget.controller
        .._web = null
        .._ready = false;
      if (_web != null) setState(() => _web = null);
      _destroyWebView();
    }
    await _server?.close();
    _fail(why);
  }

  void _destroyWebView() {
    final id = _webId;
    _webId = null;
    _nativePaused = false;
    if (id != null) {
      final platform = IslandPlatform.instance;
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(platform.destroy(id)));
    }
  }

  void _onMessage(String raw) {
    if (!mounted) return;
    final Object? message;
    try {
      message = jsonDecode(raw);
    } on FormatException {
      return;
    }
    if (message is! Map) return;
    switch (message['type']) {
      case 'ready':
        _timeout?.cancel();
        widget.controller._ready = true;
        _appliedPause = null;
        _syncVisibility();
        widget.events.onReady();
      case 'error':
        _fail('${message['message']}');
    }
  }

  void _fail(String why) {
    _timeout?.cancel();
    if (mounted) widget.events.onFailed(why);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycle = state;
    _syncVisibility();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_platformEvents?.cancel());
    _generation++;
    _timeout?.cancel();
    widget.controller
      .._web = null
      .._ready = false;
    _destroyWebView();
    final unhook = _unhook;
    unawaited((_server?.close() ?? Future<void>.value()).whenComplete(() => unhook?.call()));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final web = _web;
    if (web == null) return const SizedBox.expand();
    return WebViewWidget(
      controller: web,
      gestureRecognizers: {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)},
    );
  }
}
