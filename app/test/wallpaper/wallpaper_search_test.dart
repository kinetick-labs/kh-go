// Settings search finds Wallpaper by its name and the words people use for it, in Chinese and English.

import 'package:dsh_app/l10n/l10n.dart';
import 'package:dsh_app/ui/features/feature_catalog.dart';
import 'package:dsh_app/ui/settings/index/spots.dart';
import 'package:dsh_app/ui/settings/search/settings_search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final zh = lookupL10n(AppLocale.en);
  final en = lookupL10n(AppLocale.en);
  List<String> ids(String q) => [
    for (final h in searchSettings(q, spots: SettingsIndex.spots, features: featureSections, zh: zh, en: en))
      h.spot?.id ?? 'feature:${h.feature!.id}',
  ];

  test('Wallpaper, background, wallpaper and friends lead to it', () {
    for (final q in ['Wallpaper', 'Background', 'Chat background', 'Background image', 'Change background', 'wallpaper', 'Wallpaper', 'chat background', 'backdrop']) {
      expect(ids(q).first, Spots.wallpaper.id, reason: '$q: ${ids(q).take(4)}');
    }
    // English "background" is first of all background running (Background running); the wallpaper is listed.
    expect(ids('background').take(5), contains(Spots.wallpaper.id));
  });

  test('it lives on Theme, after the launch screen', () {
    expect(Spots.wallpaper.page, SettingsPageId.appearance);
    final all = SettingsIndex.spots.toList();
    expect(all.indexOf(Spots.wallpaper), all.indexOf(Spots.launchScreen) + 1);
  });
}
