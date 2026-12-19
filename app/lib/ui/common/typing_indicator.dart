import 'package:flutter/material.dart';

import '../fx/orbs/thinking_orb.dart';

/// Indicator while waiting for the first token: Libraries.dev's thinking orb (the ring facing you slowly deforms; the author calls it
/// the tier used for "Thinking"), size 20, as tall as one line of text. The ink color follows the theme color by default.
class TypingIndicator extends StatelessWidget {
  const TypingIndicator({super.key, this.color, this.state = OrbState.breathing});

  /// Specify ink color; defaults to the theme color.
  final Color? color;

  /// Which segment the orb performs (default [OrbState.breathing]).
  final OrbState state;

  @override
  Widget build(BuildContext context) {
    final color = this.color;
    return ThinkingOrb(
      state: state,
      size: OrbSize.px20,
      ink: color == null ? const OrbInk.theme() : OrbInk.tint(color),
    );
  }
}
