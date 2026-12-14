// The one import for UI text: `import '../../l10n/l10n.dart';`
//
//  - In widgets: `context.l10n.chatComposerHint`.
//  - Without a BuildContext (state, services, error mapping): `appL10n.xxx`.
//
// Strings live in lib/l10n/parts/<area>_en.arb; tool/l10n_merge.py merges them
// and regenerates lib/l10n/gen/.

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/widgets.dart';

import 'gen/app_localizations.dart';

export 'gen/app_localizations.dart';

/// Some things are called something else on iOS: "Files", not "Downloads".
bool get wordsForIos => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

/// The language the app shows. The app ships English only, so this is a fixed
/// locale; the class stays because call sites ask it for the active [L10n].
abstract final class AppLocale {
  static const en = Locale('en');

  /// Locales MaterialApp offers.
  static const supported = [en];

  /// Glyphs for Chinese content, which the English UI still shows (messages,
  /// file names). Typography only; no text is taken from it.
  static const glyphs = Locale('zh', 'CN');

  static Locale get current => en;

  static bool get isEnglish => true;

  static L10n get l10n => _l10n;
  static final L10n _l10n = lookupL10n(en);

  /// Kept for callers that react to a language change; there is only one.
  static void use(Locale locale) {}

  /// The one locale the app resolves, whatever the system asks for.
  static Locale resolve(Locale? chosen, List<Locale>? system) => en;
}

/// UI text for code without a BuildContext.
L10n get appL10n => AppLocale.l10n;

extension L10nContext on BuildContext {
  /// UI text in the app language. Falls back to [appL10n] where the tree has
  /// no L10n delegate (bare MaterialApps in tests).
  L10n get l10n => Localizations.of<L10n>(this, L10n) ?? AppLocale.l10n;
}

extension L10nFormat on L10n {
  /// 「Mar 5」.
  String monthDay(DateTime d) => commonMonthDay('${d.month}', d.day);
}
