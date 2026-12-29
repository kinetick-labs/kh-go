import 'package:kh_app/l10n/l10n.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('retired plugin operation notice uses the requested Japanese copy', () {
    expect(lookupL10n(AppLocale.ja).pluginsOperationHostChanged, 'ホストが切り替わったため実行されませんでした');
  });

  test('retired plugin operation notice uses the requested English copy', () {
    expect(lookupL10n(const Locale('en')).pluginsOperationHostChanged, 'Host changed — nothing was done');
  });
}
