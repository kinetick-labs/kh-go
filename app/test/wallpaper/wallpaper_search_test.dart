// Settings search finds 배경화면 by its name and the words people use for it, in Korean and English.

import 'package:kh_app/l10n/l10n.dart';
import 'package:kh_app/ui/features/feature_catalog.dart';
import 'package:kh_app/ui/settings/index/spots.dart';
import 'package:kh_app/ui/settings/search/settings_search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final ko = lookupL10n(AppLocale.ko);
  final en = lookupL10n(AppLocale.en);
  List<String> ids(String q) => [
    for (final h in searchSettings(q, spots: SettingsIndex.spots, features: featureSections, active: ko, en: en))
      h.spot?.id ?? 'feature:${h.feature!.id}',
  ];

  test('배경화면, 배경, wallpaper and friends lead to it', () {
    for (final q in ['배경화면', '배경', '채팅 배경', '배경 이미지', '배경 변경', 'wallpaper', 'Wallpaper', 'chat background', 'backdrop']) {
      expect(ids(q).first, Spots.wallpaper.id, reason: '$q: ${ids(q).take(4)}');
    }
    // English "background" is first of all background running; the wallpaper is listed.
    expect(ids('background').take(5), contains(Spots.wallpaper.id));
  });

  test('it lives on Appearance, after the launch screen', () {
    expect(Spots.wallpaper.page, SettingsPageId.appearance);
    final all = SettingsIndex.spots.toList();
    expect(all.indexOf(Spots.wallpaper), all.indexOf(Spots.launchScreen) + 1);
  });
}
