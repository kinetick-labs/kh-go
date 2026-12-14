// Plugin-view entry points on top of the dsh-ui parser
// (docs/design/native-plugins-views.md §5, §9): budgets, the cached parse,
// and what a tap hands to the app.

import 'package:flutter/painting.dart' show ImageProvider;

import '../../../l10n/l10n.dart';
import 'dsh_ui_model.dart';

/// The key in the tool result meta that holds the native card (inside the return value of `presentationMeta`).
const toolCardViewKey = 'dsh-go/view';

/// Three-tier upper limits (spec §5).
enum PluginViewBudget {
  /// Tool card: 8 KiB, 40 nodes, 6 levels; written into the conversation record.
  toolCard(DshUiProfile.toolCard),

  /// Panel: 32 KiB, 120 nodes, 8 levels.
  panel(DshUiProfile.panel),

  /// Status bar: 2 KiB, 8 nodes, 3 layers, drawn as a single line.
  strip(DshUiProfile.strip);

  const PluginViewBudget(this.profile);

  final DshUiProfile profile;
}

/// Which element the action comes from.
enum PluginActionSource { button, row, option, confirm, change, submit }

/// The user tapped once in the plugin view: the App sends invoke based on this (`id` + `args`), and attaches
/// Plugin package name, slot, and scope.
final class PluginAction {
  const PluginAction({
    required this.id,
    this.args = const {},
    required this.source,
    required this.path,
    this.gestureAt,
  });

  final String id;

  /// An evaluated plain JSON object.
  final Map<String, Object?> args;
  final PluginActionSource source;

  /// Host-only time of the originating user gesture, captured before queuing.
  /// Never read from plugin JSON or forwarded as plugin-provided arguments.
  final DateTime? gestureAt;

  PluginAction withGestureAt(DateTime time) =>
      PluginAction(id: id, args: args, source: source, path: path, gestureAt: time);

  /// The element's path in the view (`view.children[1].items[0]`), for debugging.
  final String path;

  @override
  bool operator ==(Object other) =>
      other is PluginAction &&
      other.id == id &&
      other.source == source &&
      other.path == path &&
      other.gestureAt == gestureAt &&
      _sameJson(other.args, args);

  @override
  int get hashCode => Object.hash(id, source, path, gestureAt);

  @override
  String toString() => 'PluginAction($id, $args, ${source.name}, $path)';
}

bool _sameJson(Object? a, Object? b) {
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (!b.containsKey(e.key) || !_sameJson(e.value, b[e.key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_sameJson(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

/// Send invoke and apply the effect; returns false on failure (the tapped element is restored). Don't throw.
typedef PluginActionHandler = Future<bool> Function(PluginAction action);

/// Replaces the plugin asset `asset:<path>` with a credentialed image (`/dsh-go/v1/assets/<package>/<path>`,
/// package name is supplied by the caller); returns null to draw a placeholder.
typedef PluginImageResolver = ImageProvider? Function(String src);

/// Parses + evaluates + validates a plugin view, cached by the object identity of [view] / [data]
/// (Strings by content): when data changes, pass a new object; don't mutate in place. The issues in the parse result
/// is a list of questions with paths.
DshUiParse parsePluginView(Object? view, {Object? data, PluginViewBudget budget = PluginViewBudget.panel}) =>
    _cache.get(view, data, budget.profile);

final _cache = _PluginParseCache(64);

final class _Key {
  _Key(this.view, this.data, this.profile);

  final Object? view;
  final Object? data;
  final DshUiProfile profile;

  static bool _same(Object? a, Object? b) => a is String && b is String ? a == b : identical(a, b);

  static int _hash(Object? v) => v is String ? v.hashCode : identityHashCode(v);

  @override
  bool operator ==(Object other) =>
      other is _Key && identical(other.profile, profile) && _same(other.view, view) && _same(other.data, data);

  @override
  int get hashCode => Object.hash(_hash(view), _hash(data), profile);
}

class _PluginParseCache {
  _PluginParseCache(this.capacity);

  final int capacity;
  final _entries = <_Key, DshUiParse>{};
  String? _language;
  int _accent = DshUiAppAccent.revision;

  DshUiParse get(Object? view, Object? data, DshUiProfile profile) {
    final language = AppLocale.current.languageCode;
    if (_language != language || _accent != DshUiAppAccent.revision) {
      _entries.clear();
      _language = language;
      _accent = DshUiAppAccent.revision;
    }
    final key = _Key(view, data, profile);
    final hit = _entries.remove(key);
    if (hit != null) {
      _entries[key] = hit;
      return hit;
    }
    DshUiParse parsed;
    try {
      parsed = parseDshUiPluginUncached(view, data: data, profile: profile);
    } on Object {
      // The parser's last line of defense: any unexpected event only degrades this one card.
      parsed = DshUiInvalid(DshUiIssue('view', appL10n.plugViewInvalid));
    }
    _entries[key] = parsed;
    if (_entries.length > capacity) _entries.remove(_entries.keys.first);
    return parsed;
  }
}
