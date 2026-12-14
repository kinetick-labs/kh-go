// SPDX-FileCopyrightText: 2026 CikeSeven
// SPDX-License-Identifier: MIT
// See THIRD_PARTY_NOTICES.md.
//
// There is no PageView behind the chat here, so a leftward swipe while the
// drawer is closed is simply rejected and left to whatever else wants it: a
// code block's scroll, or the Quick access panel's [QuickPanelDragRecognizer].

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Drawer drag gesture recognizer: **the same finger is held by the drawer the whole time; swipe right to pull open, swipe left to push back**.
///
/// Why write it ourselves instead of using `Scaffold.drawer`:
///
/// The gesture arena's winner is decided at the **start** of the gesture. Grab some scrollable content
/// over-rolling the leading edge and then calling `openDrawer()` is not enough: that only plays a fling animation, while this finger has already been
/// That layer's horizontal drag recognizer wins; if the finger isn't lifted and keeps sliding, all movement goes to it.
///
/// Mid-way fixes don't work either: switching the scroll content's `physics`, dynamically relaxing `drawerEdgeDragWidth`,
/// or calling `openDrawer()` afterward, neither can hand a pointer **already in flight** over to another recognizer —
/// Relaxing the drag area only affects recognizers created afterward.
///
/// So the correct approach is to join the competition from the start: the `RawGestureDetector` containing the recognizer wraps
/// The chat column, in the same arena as the inner horizontal `Scrollable`, decides by direction whether to stay or go —
/// - Drawer closed: once horizontal displacement exceeds slop, check the direction. **Reject immediately on leftward movement**, yielding the gesture to
///   horizontally scrollable content (code blocks, tables) or the quick-access panel on the right; **only accept when moving right**, start
///   Open the drawer.
/// - The drawer is open, or this gesture has been accepted: it owns both horizontal directions, and other recognizers
///   cannot capture that finger. So when the same finger swipes back to the left, progress continuously drops from 1 to 0.
/// - Reject any predominantly vertical drag; let the chat list or the conversation list inside the drawer scroll instead.
///
/// There is an iron rule in timing: **any direction determination must wait until displacement actually occurs**, and must never
/// Declares at the instant the pointer goes down (pointer down). In the arena, whoever calls `resolve(accepted)` first,
/// All other members receive `rejectGesture` — while the drawer is open, if it declares on the down event
/// On victory, the TapGestureRecognizer of the InkWell in the drawer is rejected on the spot; tapping switches conversations
/// stop working; vertical scrolling of lists inside the drawer is killed the same way. The reason Scrollable can coexist with Tap
/// is that the drag recognizer patiently waits past slop and lets Tap win first on release.
/// This recognizer follows the same timing: if the finger has not moved before release, declare nothing and let the tap through fully.
class DrawerDragRecognizer extends OneSequenceGestureRecognizer {
  DrawerDragRecognizer({
    required this.isOpen,
    required this.onStart,
    required this.onDelta,
    required this.onEnd,
    super.debugOwner,
  });

  /// Whether the drawer is currently open (even if only partially).
  ///
  /// Once open, no more direction filtering: both directions belong to the drawer—the same finger can push the drawer halfway
  /// Pulling back again, recognizing only one side would make the recognizer exit mid-gesture, and the other side would have nobody following the finger.
  final ValueGetter<bool> isOpen;

  final VoidCallback onStart;

  /// Horizontal displacement delta (pixels, positive to the right).
  final ValueChanged<double> onDelta;

  /// Gesture end: carries horizontal velocity (pixels/second, positive to the right), used to decide whether it lands fully open or fully closed.
  final ValueChanged<double> onEnd;

  /// Displacement to accumulate before determining horizontal intent.
  ///
  /// Fixed at 8 logical pixels: don't replace it with a larger threshold like `kPanSlop` (36px) and wait. Internally
  /// A horizontal `Scrollable` may also choose a different touch slop based on the device's `gestureSettings`,
  /// So `kTouchSlop` (18px) is not the actual threshold on all devices, nor can 8px alone guarantee
  /// The drawer always wins first. When closed, it only accepts rightward intent: that's the direction to pull the drawer open, and there's no other page to swipe to.
  ///
  /// Regression tests should move in small steps at real-device pace: a single move spanning 50px crosses the line outright, hiding races.
  static const double _slop = 8.0;

  /// Vertical yield threshold: this implementation fixes it at `kTouchSlop` (18px), which is looser than the horizontal check,
  /// Ensure "wants to scroll list"  isn't misjudged as opening the drawer.
  static const double _verticalSlop = kTouchSlop;

  /// Which way a finger slides counts as "pull open": drawer on the left, slide right.
  @protected
  double get openingSign => 1;

  /// When closed, whether sliding [distance] in the opening direction is enough to commit (already past [_slop]).
  @protected
  bool opensAfter(double distance, PointerDeviceKind kind) => true;

  /// The velocity handed to [onEnd] when the gesture ends ([PointerUpEvent] or [PointerCancelEvent]).
  @protected
  double endVelocity(PointerEvent event) => _velocity?.getVelocity().pixelsPerSecond.dx ?? 0;

  Offset _accum = Offset.zero;
  bool _accepted = false;
  VelocityTracker? _velocity;

  @override
  String get debugDescription => 'drawer drag';

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _accum = Offset.zero;
    _accepted = false;
    _velocity = VelocityTracker.withKind(event.kind);
    startTrackingPointer(event.pointer, event.transform);
    // Even with the drawer open, you **must not** commit here: accepting immediately makes the arena reject at the same position on the spot
    // the TapGestureRecognizer; conversation items in the drawer can no longer be tapped (see class docs). Direction determination
    // Always defer until the first PointerMoveEvent; taps with no movement before release pass through completely.
  }

  @override
  void handleEvent(PointerEvent event) {
    _velocity?.addPosition(event.timeStamp, event.localPosition);

    if (event is PointerMoveEvent) {
      if (_accepted) {
        onDelta(event.delta.dx);
        return;
      }
      _accum += event.delta;
      // Mostly vertical: this is scrolling the chat list (or the conversation list in the drawer); let it have it.
      if (_accum.dy.abs() > _verticalSlop && _accum.dy.abs() > _accum.dx.abs()) {
        resolve(GestureDisposition.rejected);
        stopTrackingPointer(event.pointer);
        return;
      }
      if (_accum.dx.abs() < _slop) return;
      // Horizontal intent is established. When the drawer is open, both left and right belong to the drawer (right keeps opening it, left pushes it back),
      // When off, only rightward is recognized — leftward belongs to horizontal scrolling or the quick-access panel; leave it to them.
      final open = isOpen();
      final towards = _accum.dx * openingSign;
      if (open || towards > 0) {
        if (!open && !opensAfter(towards, event.kind)) return;
        _accepted = true;
        onStart();
        resolve(GestureDisposition.accepted);
        // The movement accumulated during slop must not be lost, or the drawer will 'jump' before following the finger.
        onDelta(_accum.dx);
      } else {
        resolve(GestureDisposition.rejected);
        stopTrackingPointer(event.pointer);
      }
      return;
    }

    if (event is PointerUpEvent || event is PointerCancelEvent) {
      if (_accepted) {
        onEnd(endVelocity(event));
      }
      stopTrackingPointer(event.pointer);
      _accepted = false;
    }
  }

  /// The arena judges us the winner (possibly a default win after someone else exits).
  ///
  /// **It must not double as "start tracking" here**. On tiny displacement or a simple tap, horizontal intent is not yet
  /// is recognized, other recognizers also give up because they do not have enough slop—so the arena awards the win
  /// By default it's assigned to the only remaining one of us; if tracking starts here, a light tap on the screen and after release the drawer
  /// It will pop open by itself.
  ///
  /// so only the path in [handleEvent] that actually determined a rightward intent (or that the drawer is open) is accepted;
  /// Passive wins never do anything.
  @override
  void acceptGesture(int pointer) {}

  @override
  void rejectGesture(int pointer) {
    stopTrackingPointer(pointer);
    _accepted = false;
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}
}

/// Dragging the right-side quick-access panel: mirrored from the drawer, pull **left** to open and push right to close, all with the same finger throughout
/// It belongs to it, same as vertical yielding and 'never commit on pointer down'.
///
/// Only one difference: when closed, sliding left must exceed the device's touch slop (strictly greater than) to commit. Horizontal
/// Scrolling code blocks and tables, and horizontal swipes on charts and card stacks, use the same threshold and the same comparison, while
/// Events are sent to the innermost recognizer first, so if there is such content under the finger, it always wins first: swipe left
/// swipes always belong to them and must not be stolen by the panel. Recognizers don't need to know what's under the finger. Android's
/// slop is about 8dp, the same as the drawer's threshold distance; [gestureSettings] must match `Scrollable`
/// Also taken from MediaQuery; otherwise the thresholds on both sides would be inconsistent.
///
/// When the system takes the finger away (edge back gesture), there is no "fling": only look at how far it was pulled; otherwise, swiping left
/// The speed will fling the panel away.
class QuickPanelDragRecognizer extends DrawerDragRecognizer {
  QuickPanelDragRecognizer({
    required super.isOpen,
    required super.onStart,
    required super.onDelta,
    required super.onEnd,
    super.debugOwner,
  });

  @override
  double get openingSign => -1;

  @override
  bool opensAfter(double distance, PointerDeviceKind kind) => distance > computeHitSlop(kind, gestureSettings);

  @override
  double endVelocity(PointerEvent event) => event is PointerCancelEvent ? 0 : super.endVelocity(event);

  @override
  String get debugDescription => 'quick panel drag';
}
