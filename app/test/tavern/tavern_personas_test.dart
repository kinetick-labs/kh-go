import 'dart:async';

import 'package:kh_app/l10n/l10n.dart';
import 'package:kh_app/tavern/tavern_preview.dart';
import 'package:kh_app/tavern/tavern_provider.dart';
import 'package:kh_app/ui/tavern/tavern_chat_page.dart';
import 'package:kh_app/ui/tavern/tavern_personas.dart';
import 'package:kh_app/ui/theme/theme.dart';
import 'package:kh_tavern/kh_tavern.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';

Future<void> _open(WidgetTester tester, PreviewTavern tavern, Widget home) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [tavernProvider.overrideWith((ref) => tavern)],
      child: MaterialApp(
        theme: withTestFonts(buildLightTheme()),
        locale: const Locale('en'),
        supportedLocales: const [Locale('en')],
        localizationsDelegates: const [L10n.delegate, ...GlobalMaterialLocalizations.delegates],
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Brings [target] to the middle of the page, clear of the save bar.
Future<void> _center(WidgetTester tester, Finder target) async {
  unawaited(Scrollable.ensureVisible(tester.element(target), alignment: 0.5));
  await tester.pumpAndSettle();
}

Finder _input(String key) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TextField));

PreviewTavern _tavern() => PreviewTavern(tick: const Duration(milliseconds: 1));

class _RetryDefault extends PreviewTavern {
  var fail = true;

  @override
  Future<void> setDefaultPersona(String? personaId) async {
    if (fail) {
      fail = false;
      throw StateError('selection temporarily unavailable');
    }
    await super.setDefaultPersona(personaId);
  }
}

void main() {
  testWidgets('retrying default selection updates the persona created on the first save', (tester) async {
    final tavern = _RetryDefault();
    await _open(tester, tavern, const TavernPersonasPage());
    await tester.tap(find.byKey(const ValueKey('tavern-persona-new')));
    await tester.pumpAndSettle();
    await tester.enterText(_input('tavern-persona-name'), 'First');
    await tester.tap(find.byKey(const ValueKey('tavern-persona-save')));
    await tester.pumpAndSettle();
    final first = (await tavern.watchPersonas().first).single;
    expect(find.byType(TavernPersonaEditPage), findsOneWidget);

    await tester.enterText(_input('tavern-persona-name'), 'Edited on retry');
    await tester.tap(find.byKey(const ValueKey('tavern-persona-save')));
    await tester.pumpAndSettle();
    final personas = await tavern.watchPersonas().first;
    expect(personas.map((p) => (p.id, p.name)), [(first.id, 'Edited on retry')]);
    expect((await tavern.personaSelection()).defaultPersonaId, first.id);
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the first persona becomes the default', (tester) async {
    final tavern = _tavern();
    await _open(tester, tavern, const TavernPersonasPage());
    expect(find.text('No personas yet'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tavern-persona-new')));
    await tester.pumpAndSettle();
    await tester.enterText(_input('tavern-persona-name'), '阿遥');
    await tester.enterText(_input('tavern-persona-description'), '镇上新来的医生，话不多。');
    await tester.tap(find.byKey(const ValueKey('tavern-persona-save')));
    await tester.pumpAndSettle();

    expect(find.byType(TavernPersonaEditPage), findsNothing);
    expect(find.text('阿遥'), findsOneWidget);
    expect(find.text('Default'), findsOneWidget);
    final selection = await tavern.personaSelection();
    expect(selection.persona?.name, '阿遥');
    expect(selection.persona?.description, '镇上新来的医生，话不多。');
  });

  testWidgets('a persona without a name is not saved', (tester) async {
    final tavern = _tavern();
    await _open(tester, tavern, const TavernPersonaEditPage());
    await tester.tap(find.byKey(const ValueKey('tavern-persona-save')));
    await tester.pumpAndSettle();
    expect(find.text('A name is needed'), findsOneWidget);
    expect(await tavern.watchPersonas().first, isEmpty);
  });

  testWidgets('a chat picks its own persona from the composer key', (tester) async {
    final tavern = _tavern();
    final doctor = await tavern.createPersona(name: '阿遥');
    final sailor = await tavern.createPersona(name: '老周');
    await tavern.setDefaultPersona(doctor.id);
    final chat = await tavern.createChat('sample-innkeeper');
    await _open(tester, tavern, TavernChatPage(chatId: chat));

    expect(find.byTooltip('As 阿遥'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tavern-persona-key')));
    await tester.pumpAndSettle();
    expect(find.text('In this chat you are'), findsOneWidget);
    // Each persona shows with its own picture.
    expect(
      find.descendant(
        of: find.byKey(ValueKey('tavern-persona-pick-${sailor.id}')),
        matching: find.byType(TavernPersonaAvatar),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(ValueKey('tavern-persona-pick-${sailor.id}')));
    await tester.pumpAndSettle();

    final selection = await tavern.personaSelection(chatId: chat);
    expect(selection.source, PersonaSelectionSource.chat);
    expect(selection.persona?.name, '老周');
    expect(find.byTooltip('As 老周'), findsOneWidget);

    // Back to the default.
    await tester.tap(find.byKey(const ValueKey('tavern-persona-key')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tavern-persona-follow')));
    await tester.pumpAndSettle();
    expect((await tavern.personaSelection(chatId: chat)).source, PersonaSelectionSource.globalDefault);
  });

  testWidgets('deleting from the editor asks, then removes it', (tester) async {
    final tavern = _tavern();
    final persona = await tavern.createPersona(name: '阿遥');
    await _open(tester, tavern, const TavernPersonasPage());

    await tester.tap(find.byKey(ValueKey('tavern-persona-${persona.id}')));
    await tester.pumpAndSettle();
    await _center(tester, find.byKey(const ValueKey('tavern-persona-delete')));
    await tester.tap(find.byKey(const ValueKey('tavern-persona-delete')));
    await tester.pumpAndSettle();
    expect(find.text('Delete “阿遥”?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.byType(TavernPersonaEditPage), findsNothing);
    expect(find.text('No personas yet'), findsOneWidget);
  });
}
