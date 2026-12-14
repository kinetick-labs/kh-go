// Portions derived from Libraries.dev Bot avatars (https://github.com/Jakubantalik/Libraries.dev), MIT, Copyright (c) 2026 Jakub Antalik. See THIRD_PARTY_NOTICES.md.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../theme/motion.dart';
import 'bot_avatar_bakery.dart';
import 'bot_avatar_color.dart';
import 'bot_avatar_engine.dart';
import 'bot_avatar_fur.dart';
import 'bot_avatar_paint.dart';
import 'bot_avatar_types.dart';

export 'bot_avatar_engine.dart' show BotAvatarJump, BotAvatarPose, BotAvatarSim;
export 'bot_avatar_fur.dart' show FurStyle;
export 'bot_avatar_types.dart';

/// Color source for the bot avatar.
enum BotAvatarPalette {
  /// Follows the theme: the main hue and a few neighboring hues, with reduced saturation; light and dark follow the theme.
  theme,

  /// The author's original palette: each shape's own color (fairly vivid).
  author,
}

/// Theme-following avatar palette: five neighboring hues on either side of the primary hue, with saturation lowered (same approach as CallPalette).
abstract final class BotAvatarColors {
  static List<Color> tones(ColorScheme scheme, Brightness brightness) {
    final base = HSLColor.fromColor(scheme.primary);
    // A grey theme still gets some colour; a loud one is calmed down.
    final sat = (base.saturation * 0.8).clamp(0.34, 0.55);
    final light = brightness == Brightness.light;
    final l = light ? 0.68 : 0.62;
    Color tone(double shift, double s, double lightness) =>
        HSLColor.fromAHSL(1, (base.hue + shift) % 360, s.clamp(0.0, 1.0), lightness.clamp(0.0, 1.0)).toColor();
    return [
      tone(-44, sat * 0.9, l + 0.04),
      tone(-20, sat, l),
      tone(0, sat * 1.1, l - 0.04),
      tone(22, sat, l + 0.02),
      tone(46, sat * 0.85, l + 0.06),
    ];
  }
}

/* FNV-1a over the UTF-16 units, as the author's seed from the React id */
int _fnv(String s) {
  var h = 2166136261;
  for (final c in s.codeUnits) {
    h = ((h ^ c) * 16777619) & 0xFFFFFFFF;
  }
  return h;
}

/* mixed (murmur3's finaliser) for picking a type and a tone: ids that differ
   in their last character differ in FNV's low bits only */
int _mixed(String s) {
  var h = _fnv(s);
  h ^= h >> 16;
  h = (h * 0x7feb352d) & 0xFFFFFFFF;
  h ^= h >> 15;
  h = (h * 0x846ca68b) & 0xFFFFFFFF;
  return h ^ (h >> 16);
}

/// Animated robot avatar (ported from Libraries.dev Bot avatars): a plush or glossy plastic body,
/// A face that looks around, blinks, and hops; its state follows the agent's real state.
///
/// Size and cost:
/// - The layout occupies only a [size] square; the visual extends outward to 1.5x (leaving a bit more above), and jumping and flipping
///   will not be clipped; parent levels must not clip it with something like ClipRect.
/// - Rows of small avatars (24–48) in lists use still frames: draw once and cache as an image, so all avatars with the same appearance
///   shared; only when state changes or it's tapped does it come alive for a while, then return to the still frame after the transition.
/// - Only [live] (default when working) draws every frame; it's best to have only one or two animating at once on a screen.
/// - When plush and plastic first appear in a certain shape, they must be baked once in a background isolate (the body takes a few milliseconds; plush fur
///   tens to hundreds of milliseconds), the avatar is transparent before it's baked, then fades in; afterwards the same shape is shared.
/// - When the system requests reduced motion, draw only the still pose for that state, no looping, and no jump on tap either.
class BotAvatar extends StatefulWidget {
  const BotAvatar({
    super.key,
    this.id,
    this.type,
    this.state = BotAvatarState.idle,
    this.size = 64,
    this.shading = BotAvatarShading.fabric,
    this.palette = BotAvatarPalette.theme,
    this.color,
    this.ink,
    this.face,
    this.brightness,
    this.saturation,
    this.seed,
    this.speed = 1,
    this.paused = false,
    this.live,
    this.interactive = true,
    this.turn = 1,
    this.whirl = 0,
    this.jump = const BotAvatarJump(),
    this.fur = const FurStyle(),
    this.semanticLabel,
    this.excludeFromSemantics = false,
  });

  /// Source of stable mapping (bot / agent / preset id): the same id always gets the same shape, the same
  /// hue and the same blink rhythm. If [type] and [seed] are given explicitly, the explicit values win.
  final String? id;

  /// Body shape; if absent, chosen by [id]; if neither, it's clover.
  final BotAvatarType? type;

  /// state; see the mapping notes for [BotAvatarState]. There is a transition when switching, so switching on every token is fine.
  final BotAvatarState state;

  /// Layout side length (logical pixels).
  final double size;

  /// Material: fabric (plush, the author's default) or plastic (glossy plastic), plus crisp/smooth/flat.
  final BotAvatarShading shading;

  /// Which color scheme to use when [color] isn't given.
  final BotAvatarPalette palette;

  /// Body color; if provided, [palette] is not used.
  final Color? color;

  /// Face color; defaults to dark, use a light color on a dark body.
  final Color? ink;

  /// Only eyes, or add a mouth that changes with state; default based on shape.
  final BotAvatarFace? face;

  /// The author's brightness / saturation (above 1.5 saturation is more vivid), default by color source: theme colors are left unprocessed,
  /// Author colors use the shape's built-in values.
  final double? brightness;
  final double? saturation;

  /// 0–1, offsets the blinking and gazing rhythms; by default computed from [id] (or the instance).
  final double? seed;

  /// Animation speed multiplier.
  final double speed;

  /// Freezes into that state's still pose (an offline agent can use sleeping, or idle + paused).
  final bool paused;

  /// Whether to animate every frame; when null, only working animates, other states draw a still frame (when tapped or state changes, it will
  /// temporarily animate).
  final bool? live;

  /// Tap to jump up and spin once.
  final bool interactive;

  /// How much the head turns left/right when idle, 0–2.
  final double turn;

  /// Trailing tail while spinning; 0 off (author default), 1 on.
  final double whirl;

  /// Jump parameters (the author's Jump group).
  final BotAvatarJump jump;

  /// Fluffy style (the author's fur* group).
  final FurStyle fur;

  /// Screen reader text; by default the author's "Clover bot, idle"  style. When the name and status are already written beside it,
  /// Sets [excludeFromSemantics].
  final String? semanticLabel;
  final bool excludeFromSemantics;

  /// Drops cached master images. Mounted avatars own separate handles.
  static void clearStillCache() => _StillCache.clear();

  /// Select shape by id (stable).
  static BotAvatarType typeFor(String id) => BotAvatarType.values[_mixed(id) % BotAvatarType.values.length];

  /// Seed for the blink rhythm computed from the id, 0–1 (the same kind of hash the author computes from the React id).
  static double seedFor(String id) => (_fnv(id) % 1000) / 1000;

  /// Pick one from the theme tones by id (stable).
  static int toneFor(String id) => (_mixed(id) ~/ BotAvatarType.values.length) % 5;

  @override
  State<BotAvatar> createState() => _BotAvatarState();
}

const _fadeIn = Duration(milliseconds: 300);
/* how long a still avatar stays awake after a switch or a tap: the longest
   switch (1.4 s) and the last hop's landing, or a tap's jump */
const _wakeFor = 2.2;

class _BotAvatarState extends State<BotAvatar> with SingleTickerProviderStateMixin {
  late final BotAvatarSim _sim;
  late final Ticker _ticker;
  final _frame = _Frame();
  final _rs = BotAvatarRenderState();
  Duration _last = Duration.zero;
  double _wake = 0;
  bool _shown = false;
  bool _listening = false;
  ui.Image? _still;
  String? _stillKey;

  BotAvatarType get _type => widget.type ?? (widget.id != null ? BotAvatar.typeFor(widget.id!) : BotAvatarType.clover);

  @override
  void initState() {
    super.initState();
    final seed = widget.seed ?? BotAvatar.seedFor(widget.id ?? '${identityHashCode(this)}');
    _sim = BotAvatarSim(seed.clamp(0.0, 1.0), widget.state)
      ..setTurn(widget.turn.clamp(0.0, 2.0))
      ..setJump(widget.jump);
    _ticker = createTicker(_tick);
  }

  @override
  void didUpdateWidget(BotAvatar old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state) {
      _sim.setState(widget.state);
      _wake = _wakeFor;
    }
    _sim
      ..setTurn(widget.turn.clamp(0.0, 2.0))
      ..setJump(widget.jump);
  }

  @override
  void dispose() {
    _ticker.dispose();
    if (_listening) BotAvatarBakery.instance.removeListener(_landed);
    _still?.dispose();
    _rs.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _landed() {
    if (mounted) setState(() {});
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    _sim.update(dt * widget.speed);
    if (_wake > 0) _wake = math.max(0, _wake - dt);
    // awake only for a switch or a tap: back to the still frame once it settles
    if (_wake == 0 && !_liveByProps && !_sim.jumping) setState(() {});
    _frame.tick();
  }

  bool get _liveByProps => widget.live ?? widget.state == BotAvatarState.working;

  void _poke() {
    _sim.poke();
    setState(() => _wake = _wakeFor);
  }

  BotAvatarLook _look(BuildContext context) {
    final type = _type;
    final preset = type.preset;
    final w = widget;
    Color picked;
    double brightness, saturation;
    if (w.color != null || w.palette == BotAvatarPalette.author) {
      picked = w.color ?? preset.color;
      brightness = w.brightness ?? preset.brightness ?? 1;
      saturation = w.saturation ?? preset.saturation ?? 1.5;
    } else {
      final theme = Theme.of(context);
      final tones = BotAvatarColors.tones(theme.colorScheme, theme.brightness);
      picked = tones[w.id != null ? BotAvatar.toneFor(w.id!) : type.index % tones.length];
      brightness = w.brightness ?? 1;
      saturation = w.saturation ?? 1;
    }
    final body = bodyColor(picked, brightness: brightness, saturation: saturation);
    return BotAvatarLook(
      type: type,
      color: body,
      ink: w.ink,
      face: w.face,
      shading: w.shading,
      vivid: saturation.clamp(1.5, 2.5) - 1.5,
      fur: w.fur,
      whirl: w.whirl.clamp(0.0, 2.0),
    );
  }

  /* the still frame of the state, shared by every avatar that looks the same */
  ui.Image? _stillImage(BotAvatarLook look, double dpr) {
    final key = '${look.id}|${widget.state.name}|${widget.size}|$dpr';
    if (_stillKey == key && _still != null) return _still;
    _still?.dispose();
    _still = _StillCache.get(key, () {
      final box = widget.size, full = box * botAvatarOverscan;
      final rec = ui.PictureRecorder();
      final c = Canvas(rec)..scale(dpr);
      final rs = BotAvatarRenderState();
      paintBotAvatar(c, box, BotAvatarPose.rest(widget.state), look, rs, dpr: dpr, still: true);
      rs.dispose();
      final pic = rec.endRecording();
      final img = pic.toImageSync((full * dpr).ceil(), (full * dpr).ceil());
      pic.dispose();
      return img;
    });
    _stillKey = key;
    return _still;
  }

  @override
  Widget build(BuildContext context) {
    final look = _look(context);
    final reduced = AppMotion.reduced(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final ready = botAvatarReady(look, widget.size, dpr);
    if (ready != !_listening) {
      // listen while a bake this avatar waits on is under way
      if (ready) {
        BotAvatarBakery.instance.removeListener(_landed);
      } else {
        BotAvatarBakery.instance.addListener(_landed);
      }
      _listening = !ready;
    }
    // hidden until its material has baked (a few hundred ms at most), then faded in
    _shown |= ready;
    final live =
        !reduced &&
        !widget.paused &&
        widget.speed > 0 &&
        (_liveByProps || _wake > 0 || (_ticker.isActive && _sim.jumping));
    if (live && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    } else if (!live && _ticker.isActive) {
      _ticker.stop();
      _wake = 0;
    }
    final box = widget.size;
    final CustomPainter painter;
    if (live || !ready) {
      _still?.dispose();
      _still = null;
      _stillKey = null;
      painter = _LivePainter(live ? _sim.pose : BotAvatarPose.rest(widget.state), look, _rs, dpr, !live, _frame);
    } else {
      painter = _StillPainter(_stillImage(look, dpr)!);
    }
    Widget child = RepaintBoundary(
      child: CustomPaint(size: Size.square(box), painter: painter),
    );
    child = AnimatedOpacity(
      opacity: _shown ? 1 : 0,
      duration: AppMotion.of(context, _fadeIn),
      curve: Curves.easeOut,
      child: child,
    );
    if (widget.interactive && !reduced && !widget.paused) {
      child = GestureDetector(behavior: HitTestBehavior.opaque, onTap: _poke, child: child);
    }
    if (widget.excludeFromSemantics) return child;
    return Semantics(
      image: true,
      label: widget.semanticLabel ?? '${_type.preset.label} bot, ${botAvatarStateLabels[widget.state]}',
      child: ExcludeSemantics(child: child),
    );
  }
}

class _Frame extends ChangeNotifier {
  void tick() => notifyListeners();
}

/* the canvas overscans the box: 1.5 times its size, a little more above */
Offset _origin(double box) =>
    Offset(-box * (botAvatarOverscan - 1) / 2, -box * ((botAvatarOverscan - 1) / 2 + botAvatarRise));

class _LivePainter extends CustomPainter {
  _LivePainter(this.pose, this.look, this.rs, this.dpr, this.still, Listenable frame) : super(repaint: frame);

  final BotAvatarPose pose;
  final BotAvatarLook look;
  final BotAvatarRenderState rs;
  final double dpr;
  final bool still;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(_origin(size.width).dx, _origin(size.width).dy);
    paintBotAvatar(canvas, size.width, pose, look, rs, dpr: dpr, still: still);
  }

  @override
  bool shouldRepaint(_LivePainter old) =>
      old.look.id != look.id || old.dpr != dpr || !identical(old.pose, pose) || old.still != still;
}

class _StillPainter extends CustomPainter {
  _StillPainter(this.image);

  final ui.Image image;

  @override
  void paint(Canvas canvas, Size size) {
    final o = _origin(size.width), full = size.width * botAvatarOverscan;
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromLTWH(o.dx, o.dy, full, full),
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(_StillPainter old) => !old.image.isCloneOf(image);
}

/// Still frames shared by every avatar that looks the same (a handle each).
abstract final class _StillCache {
  static final _images = <String, ui.Image>{};

  static void clear() {
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
  }

  static ui.Image get(String key, ui.Image Function() make) {
    var img = _images.remove(key);
    img ??= make();
    _images[key] = img;
    while (_images.length > 96) {
      _images.remove(_images.keys.first)!.dispose();
    }
    return img.clone();
  }
}
