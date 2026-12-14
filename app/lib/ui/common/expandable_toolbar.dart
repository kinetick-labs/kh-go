import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/glass.dart';
import '../theme/motion.dart';
import '../theme/shapes.dart';
import '../theme/surfaces.dart';
import 'smooth_size.dart';

/// Floating toolbar spring reveal and smooth size transition primitive (gated by `AppMotion.dynamicToolbar`).
///
/// - First appearance: from [initialScale] (default 0.92, never 0) + slight offset [slideOffset] (default 4dp)
///   pops in along [AppMotion.popCurve]; opacity follows the monotonic curve [AppMotion.enter] independently, never fed into the bounce curve;
/// - Content switch: when [animateSize] is true, the size transitions smoothly horizontally/vertically via [SmoothSize];
/// - When `!AppMotion.dynamicToolbar(context)` (including when system animations are off), pass [child] straight through, with zero animation cost.
class DynamicToolbar extends StatefulWidget {
  const DynamicToolbar({
    super.key,
    required this.child,
    this.alignment = Alignment.center,
    this.slideOffset = const Offset(0, 4),
    this.initialScale = 0.92,
    this.animateEntrance = true,
    this.animateSize = true,
    this.clipBehavior = Clip.hardEdge,
  }) : assert(initialScale > 0 && initialScale <= 1);

  final Widget child;
  final AlignmentGeometry alignment;
  final Offset slideOffset;
  final double initialScale;
  final bool animateEntrance;
  final bool animateSize;
  final Clip clipBehavior;

  @override
  State<DynamicToolbar> createState() => _DynamicToolbarState();
}

class _DynamicToolbarState extends State<DynamicToolbar> with SingleTickerProviderStateMixin {
  AnimationController? _entrance;
  bool _played = false;

  void _sync() {
    final enabled = AppMotion.dynamicToolbar(context);
    if (!enabled || !widget.animateEntrance) {
      _entrance?.stop();
      if (_entrance != null && _entrance!.value != 1) _entrance!.value = 1;
      return;
    }
    if (_played) return;
    _played = true;
    _entrance ??= AnimationController(vsync: this, duration: AppMotion.popCurve.duration);
    unawaited(_entrance!.forward(from: 0));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(DynamicToolbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animateEntrance != widget.animateEntrance) _sync();
  }

  @override
  void dispose() {
    _entrance?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = AppMotion.dynamicToolbar(context);
    if (!enabled) return widget.child;

    final body = widget.animateSize
        ? SmoothSize(
            duration: AppMotion.standard,
            curve: AppMotion.glide,
            alignment: widget.alignment,
            clipBehavior: widget.clipBehavior,
            child: widget.child,
          )
        : widget.child;

    final entrance = _entrance;
    if (!widget.animateEntrance || entrance == null) return body;

    final scaleOrigin = widget.alignment.resolve(Directionality.maybeOf(context));
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: entrance,
        child: body,
        builder: (context, child) {
          final raw = entrance.value.clamp(0.0, 1.0);
          final springT = AppMotion.popCurve.transform(raw);
          final scale = lerpDouble(widget.initialScale, 1.0, springT)!;
          final offset = Offset.lerp(widget.slideOffset, Offset.zero, springT)!;
          final opacity = AppMotion.enter.transform((raw / 0.55).clamp(0.0, 1.0));
          return Opacity(
            opacity: opacity,
            child: Transform.translate(
              offset: offset,
              child: Transform.scale(scale: scale, alignment: scaleOrigin, child: child),
            ),
          );
        },
      ),
    );
  }
}

/// A compact toolbar that expands in place, anchored to the capsule (gated by `AppMotion.dynamicToolbar`).
///
/// Smoothly expand the compact panel [panel] above (or below, controlled by [expandUpward]) the anchor toolbar ([bar], optional):
/// - Expand uses [AppMotion.layoutSpring] spring simulation (interruptible throughout, takes over initial velocity), collapse uses [AppMotion.quick]
///   + [AppMotion.exit] (exit faster than enter);
/// - Expanded state automatically hooks into `TapRegion` (tap outside to collapse) and the `Esc` shortcut to collapse;
/// - When panel content switches, resize smoothly via [SmoothSize] + crossfade;
/// - When `!AppMotion.dynamicToolbar(context)` (including the system close animation), expand/collapse directly with zero animation;
/// - Once fully collapsed, remove from the panel subtree for zero offscreen blur and hit-testing overhead.
class ExpandableToolbar extends StatefulWidget {
  const ExpandableToolbar({
    super.key,
    required this.expanded,
    required this.panel,
    this.bar,
    this.onDismiss,
    this.expandUpward = true,
    this.gap = 8,
    this.panelKey,
    this.tapGroupId,
    this.decoratePanel = true,
    this.panelPadding = const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    this.borderRadius,
    this.deferEscapeToFocus,
  });

  final bool expanded;

  /// Compact content shown when expanded; during the collapse animation, keep the previous non-empty content to prevent it from disappearing abruptly.
  final Widget? panel;

  /// Optional anchor bottom bar/top bar, sharing the same `TapRegion` group with the expanded panel.
  final Widget? bar;

  /// Callback triggered to collapse when tapping outside or pressing `Esc`.
  final VoidCallback? onDismiss;

  /// true: expands above [bar] (e.g. above the input bar); false: expands below [bar].
  final bool expandUpward;

  /// Spacing between the expanded panel and [bar] (only applies when [bar] is provided).
  final double gap;

  /// Cross-fade key used when switching different panel contents while staying expanded.
  final Key? panelKey;

  /// Custom `TapRegion` group ID, so it can share a region with capsule anchors mounted independently outside.
  final Object? tapGroupId;

  /// Whether the primitive automatically wraps it in a `GlassSurface(tier: GlassTier.chrome)` shell.
  final bool decoratePanel;

  /// Padding when [decoratePanel] is true.
  final EdgeInsetsGeometry panelPadding;

  /// Corner radius when [decoratePanel] is true; defaults to `AppShape.radiusXl`.
  final BorderRadiusGeometry? borderRadius;

  /// When this [FocusNode] has focus, leave `Esc` for the focus tree to consume itself (e.g. the input bar intercepts `Esc` first
  /// Close the panel to avoid double-triggering from the hardware key callback and the focus-tree shortcut).
  final FocusNode? deferEscapeToFocus;

  @override
  State<ExpandableToolbar> createState() => _ExpandableToolbarState();
}

class _ExpandableToolbarState extends State<ExpandableToolbar> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.standard,
    value: widget.expanded ? 1 : 0,
  )..addStatusListener(_onStatus);

  final Object _ownTapGroup = Object();
  Widget? _heldPanel;
  Key? _heldKey;
  bool _listeningEscape = false;

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && !widget.expanded && mounted) {
      setState(() {
        _heldPanel = null;
        _heldKey = null;
      });
    }
  }

  void _syncEscape() {
    final need = widget.expanded && widget.onDismiss != null;
    if (need == _listeningEscape) return;
    _listeningEscape = need;
    if (need) {
      HardwareKeyboard.instance.addHandler(_handleKey);
    } else {
      HardwareKeyboard.instance.removeHandler(_handleKey);
    }
  }

  bool _handleKey(KeyEvent event) {
    if (!widget.expanded || widget.onDismiss == null) return false;
    if (widget.deferEscapeToFocus?.hasFocus == true) return false;
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
      widget.onDismiss!();
      return true;
    }
    return false;
  }

  void _animateTo(bool open, {required bool animated}) {
    if (!animated) {
      _controller.stop();
      _controller.value = open ? 1 : 0;
      if (!open) {
        _heldPanel = null;
        _heldKey = null;
      }
      return;
    }
    if (open) {
      unawaited(
        _controller.animateWith(AppMotion.settle(AppMotion.layoutSpring, _controller.value, 1, _controller.velocity)),
      );
    } else {
      unawaited(_controller.animateTo(0, duration: AppMotion.quick, curve: AppMotion.exit));
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.expanded && widget.panel != null) {
      _heldPanel = widget.panel;
      _heldKey = widget.panelKey;
    }
    _syncEscape();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!AppMotion.dynamicToolbar(context) && _controller.isAnimating) {
      _animateTo(widget.expanded, animated: false);
    }
  }

  @override
  void didUpdateWidget(ExpandableToolbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.expanded && widget.panel != null) {
      _heldPanel = widget.panel;
      _heldKey = widget.panelKey;
    }
    _syncEscape();
    if (oldWidget.expanded != widget.expanded) {
      _animateTo(widget.expanded, animated: AppMotion.dynamicToolbar(context));
    }
  }

  @override
  void dispose() {
    if (_listeningEscape) HardwareKeyboard.instance.removeHandler(_handleKey);
    _controller.dispose();
    super.dispose();
  }

  Widget _buildPanel(BuildContext context, bool animated) {
    final content = widget.expanded ? (widget.panel ?? _heldPanel) : _heldPanel;
    if (content == null) return const SizedBox.shrink();

    final align = widget.expandUpward ? Alignment.bottomCenter : Alignment.topCenter;
    Widget inner = KeyedSubtree(key: widget.expanded ? widget.panelKey : _heldKey, child: content);
    if (animated) {
      inner = SmoothSize(
        duration: AppMotion.standard,
        curve: AppMotion.glide,
        alignment: align,
        child: AnimatedSwitcher(
          duration: AppMotion.quick,
          switchInCurve: AppMotion.enter,
          switchOutCurve: AppMotion.exit,
          child: inner,
        ),
      );
    }

    if (widget.decoratePanel) {
      inner = GlassSurface(
        tier: GlassTier.chrome,
        borderRadius: widget.borderRadius ?? AppShape.radiusXl,
        padding: widget.panelPadding,
        child: Material(type: MaterialType.transparency, child: inner),
      );
    }

    if (widget.bar != null && widget.gap > 0) {
      inner = Padding(
        padding: widget.expandUpward ? EdgeInsets.only(bottom: widget.gap) : EdgeInsets.only(top: widget.gap),
        child: inner,
      );
    }
    return inner;
  }

  @override
  Widget build(BuildContext context) {
    final animated = AppMotion.dynamicToolbar(context);
    final showPanel = widget.expanded || _controller.value > 0 || _controller.isAnimating;
    final align = widget.expandUpward ? Alignment.bottomCenter : Alignment.topCenter;

    Widget? animatedPanel;
    if (showPanel) {
      final panelWidget = _buildPanel(context, animated);
      if (!animated) {
        animatedPanel = widget.expanded ? panelWidget : null;
      } else {
        animatedPanel = RepaintBoundary(
          child: AnimatedBuilder(
            animation: _controller,
            child: panelWidget,
            builder: (context, child) {
              final t = _controller.value.clamp(0.0, 1.0);
              if (t <= 0) return const SizedBox.shrink();
              final opacity = AppMotion.enter.transform((t / 0.7).clamp(0.0, 1.0));
              final scale = 0.95 + 0.05 * t;
              final dy = (widget.expandUpward ? 6.0 : -6.0) * (1 - t);
              return ClipRect(
                clipBehavior: t < 0.999 ? Clip.hardEdge : Clip.none,
                child: Align(
                  alignment: align,
                  heightFactor: t,
                  child: Opacity(
                    opacity: opacity,
                    child: Transform.translate(
                      offset: Offset(0, dy),
                      child: Transform.scale(scale: scale, alignment: align, child: child),
                    ),
                  ),
                ),
              );
            },
          ),
        );
      }
    }

    final bar = widget.bar;
    final body = bar == null
        ? (animatedPanel ?? const SizedBox.shrink())
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: widget.expandUpward ? [?animatedPanel, bar] : [bar, ?animatedPanel],
          );

    return TapRegion(
      groupId: widget.tapGroupId ?? _ownTapGroup,
      enabled: widget.expanded && widget.onDismiss != null,
      onTapOutside: (_) => widget.onDismiss?.call(),
      child: body,
    );
  }
}
