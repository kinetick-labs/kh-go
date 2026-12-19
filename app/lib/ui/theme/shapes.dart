// SPDX-FileCopyrightText: 2026 CikeSeven
// SPDX-License-Identifier: MIT
// See THIRD_PARTY_NOTICES.md.

import 'package:flutter/material.dart';

import 'squircle.dart';

/// Corner-radius vocabulary: **five levels + capsule**, all with continuous curvature.
///
/// Adjacent levels differ by about 1.4x, distinguishable to the eye, and each level has a fixed purpose:
///
/// | Level | Radius | Purpose |
/// |---|---|---|
/// | xs | 6 | Inline code, badges, progress bar ends |
/// | sm | 10 | Chip, tool icon block, small buttons, menu item highlight |
/// | md | 14 | cards, code wells, input fields, menus, primary buttons |
/// | lg | 20 | user bubbles, approval cards, settings group cards |
/// | xl | 28 | composer, bottom sheets, dialogs |
/// | pill | — | Top bar pill, model pill, send button, thinking pill (StadiumBorder) |
///
/// The official KH Go Web scale is 4/8/12/16/20/28 (panel = 28); here on touchscreens the whole
/// Slightly larger, but keep 28 as the outermost container radius, consistent with the official composer.
abstract final class AppShape {
  static const xs = 6.0;
  static const sm = 10.0;
  static const md = 14.0;
  static const lg = 20.0;
  static const xl = 28.0;

  static const radiusXs = BorderRadius.all(Radius.circular(xs));
  static const radiusSm = BorderRadius.all(Radius.circular(sm));
  static const radiusMd = BorderRadius.all(Radius.circular(md));
  static const radiusLg = BorderRadius.all(Radius.circular(lg));
  static const radiusXl = BorderRadius.all(Radius.circular(xl));

  /// Card / code well / menu.
  static const card = SquircleBorder(borderRadius: radiusMd);

  /// User bubble / approval card.
  static const bubble = SquircleBorder(borderRadius: radiusLg);

  /// Dialog / input bar.
  static const dialog = SquircleBorder(borderRadius: radiusXl);

  /// Bottom sheet: only the top two corners.
  static const sheet = SquircleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(xl)));

  /// Capsule (radius follows height, always semicircular ends).
  static const pill = StadiumBorder();

  /// Continuous rounded corners with a thin line.
  static SquircleBorder outlined(Color color, {double radius = md, double width = 1}) => SquircleBorder(
    borderRadius: BorderRadius.all(Radius.circular(radius)),
    side: BorderSide(color: color, width: width),
  );
}

/// Spacing scale (mostly multiples of 4; 2/6 for compact inline rows).
///
/// Page side padding 16 (phone); messages within the same turn 8, between turns 24; card padding 14–16.
abstract final class AppSpace {
  static const xxs = 2.0;
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 24.0;
  static const xxxl = 32.0;

  /// Horizontal page padding.
  static const gutter = 16.0;

  /// Vertical spacing within the same turn (tool row ↔ body text).
  static const inTurn = 8.0;

  /// Vertical spacing between turns (previous answer → next user message).
  static const betweenTurns = 24.0;

  /// Maximum body reading width (centered on tablet / landscape / unfolded foldable). Matches KH Go official
  /// Same tier as `--dsh-chat-content-width: 748px`.
  static const readingWidth = 720.0;

  /// Controls floating over the reading column (input bar, todo / goal bars, slash panel, empty-state suggestions)
  /// Distance from both sides of the reading column: 12, same as the margin from the screen edges on phones, so each side is 4 wider than the body text.
  static const floatInset = 12.0;

  /// The max width for those controls: the reading column minus [floatInset] on both sides.
  static const floatingWidth = readingWidth - 2 * floatInset;
}
