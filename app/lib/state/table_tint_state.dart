import 'dart:async';
import 'dart:ui' show Color;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whether to fill the table background.
///
/// Affects only pipe tables in reply body: code blocks, blockquotes, and all other body text are unaffected.
enum TableTint {
  /// Header has a light background; body follows the main text. This is the default and how it looked before this setting was added.
  follow,

  /// The header has a light background and every other row is a shade lighter; the whole table reads like a card and is easy to scan when there are many rows.
  fill,

  /// Neither the header nor the body has a background; only grid lines and text remain.
  none,
}

/// The two fill colors required for each of the three tiers.
///
/// [header] is never empty: passing null for `TableStyle.headerBackground` falls back to the theme color,
/// So "no fill" must explicitly be transparent. [stripe] null means do not draw alternating rows.
({Color header, Color? stripe}) tableTintFills(
  TableTint tint, {
  required Color headerColor,
  required Color stripeColor,
}) => switch (tint) {
  TableTint.follow => (header: headerColor, stripe: null),
  TableTint.fill => (header: headerColor, stripe: stripeColor),
  TableTint.none => (header: transparentFill, stripe: null),
};

/// An explicit transparent color, not `Colors.transparent`: the state layer does not import Flutter's
/// material package; this file also runs in pure Dart tests.
const transparentFill = Color(0x00000000);

/// Table background color is stored locally; settings page writes, renderer reads, through the same provider.
class TableTintController extends Notifier<TableTint> {
  static const key = 'chat.table_tint';

  @override
  TableTint build() {
    unawaited(_read());
    return TableTint.follow;
  }

  Future<void> _read() async {
    final TableTint? stored;
    try {
      final prefs = await SharedPreferences.getInstance();
      stored = TableTint.values.asNameMap()[prefs.getString(key)];
    } catch (_) {
      // Pure Dart tests have no SharedPreferences: stay at the default tier.
      return;
    }
    if (stored != null && stored != state) state = stored;
  }

  Future<void> set(TableTint tint) async {
    if (tint == state) return;
    state = tint;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, tint.name);
    } catch (_) {
      // If it cannot be saved, it applies only to this session and does not interrupt the settings page.
    }
  }
}

final tableTintProvider = NotifierProvider<TableTintController, TableTint>(TableTintController.new);
