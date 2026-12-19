// SPDX-FileCopyrightText: 2026 CikeSeven
// SPDX-License-Identifier: MIT
// See THIRD_PARTY_NOTICES.md.

import 'package:flutter/material.dart';

import '../theme/motion.dart';
import 'smooth_size.dart';

/// Page stack inside the bottom sheet.
///
/// The sheet owns its own page stack: entering a secondary page is a push, and finishing selection is a pop, while the sheet itself doesn't move. Avoid
/// "opening a new sheet with a context that is being unmounted, closing the whole stack after selection, and being unable to return to the previous layer".
class SheetNavigator extends StatefulWidget {
  const SheetNavigator({super.key, required this.root});

  final WidgetBuilder root;

  static SheetNavigatorState of(BuildContext context) {
    final state = context.findAncestorStateOfType<SheetNavigatorState>();
    // l10n:keep developer-only assertion
    assert(state != null, 'This widget is not inside a SheetNavigator');
    return state!;
  }

  /// Returns null when not inside `SheetNavigator` — `SheetHeader` uses this to decide whether to draw back or close.
  static SheetNavigatorState? maybeOf(BuildContext context) => context.findAncestorStateOfType<SheetNavigatorState>();

  @override
  State<SheetNavigator> createState() => SheetNavigatorState();
}

class SheetNavigatorState extends State<SheetNavigator> {
  final List<WidgetBuilder> _stack = [];

  /// Whether the last one was push(true) or pop(false): determines which way each page moves.
  bool _forward = true;

  bool get canPop => _stack.isNotEmpty;

  void push(WidgetBuilder page) => setState(() {
    _forward = true;
    _stack.add(page);
  });

  void pop() {
    if (_stack.isEmpty) return;
    setState(() {
      _forward = false;
      _stack.removeLast();
    });
  }

  @override
  Widget build(BuildContext context) {
    final builder = _stack.isEmpty ? widget.root : _stack.last;
    final duration = AppMotion.of(context, AppMotion.standard);
    final current = ValueKey(_stack.length);
    // Same directional feel as full-page routes: on push the new page enters from the right and the old page exits left; on pop it is reversed.
    const travel = 0.12;
    final incomingFrom = Offset(_forward ? travel : -travel, 0);
    final outgoingTo = Offset(_forward ? -travel : travel, 0);
    return SmoothSize(
      duration: duration,
      curve: AppMotion.enter,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: duration,
        switchInCurve: AppMotion.enter,
        switchOutCurve: AppMotion.exit,
        transitionBuilder: (child, animation) {
          // The exiting page's animation plays backward from 1 to 0: begin records where it is going.
          final incoming = child.key == current;
          return SlideTransition(
            position: Tween<Offset>(begin: incoming ? incomingFrom : outgoingTo, end: Offset.zero).animate(animation),
            child: FadeTransition(opacity: animation, child: child),
          );
        },
        layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
        child: KeyedSubtree(
          key: ValueKey(_stack.length),
          child: Builder(builder: builder),
        ),
      ),
    );
  }
}
