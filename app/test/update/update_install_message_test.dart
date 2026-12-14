import 'package:dsh_app/l10n/l10n.dart';
import 'package:dsh_app/state/update_state.dart';
import 'package:dsh_app/ui/update/update_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => AppLocale.use(AppLocale.en));

  test('Chinese unknown outcome does not claim cancellation or native submission', () {
    AppLocale.use(AppLocale.en);
    expect(describeUpdateProblem(UpdateProblem.installUnconfirmed), (
      'Installation result not yet confirmed',
      'The installation package has been kept. You can first check the system prompt, then retry or open it with the system installer.',
    ));
    expect(describeUpdateProblem(UpdateProblem.installCancelled).$1, 'Installation cancelled');
  });

  test('English unknown outcome remains distinct from explicit cancellation', () {
    AppLocale.use(AppLocale.en);
    expect(describeUpdateProblem(UpdateProblem.installUnconfirmed), (
      'Installation result not confirmed',
      'The package is saved. Check any system prompts, then retry or open it with the system installer.',
    ));
    expect(describeUpdateProblem(UpdateProblem.installCancelled).$1, isNot('Installation result not confirmed'));
  });
}
