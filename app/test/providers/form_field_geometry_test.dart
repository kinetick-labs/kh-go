import 'dart:io';

import 'package:dsh_app/remote/secret_store.dart';
import 'package:dsh_app/state/connection_state.dart';
import 'package:dsh_app/state/hosts_state.dart';
import 'package:dsh_app/state/providers_state.dart';
import 'package:dsh_app/ui/features/preset_editor/preset_editor_page.dart';
import 'package:dsh_app/ui/providers/provider_form_page.dart';
import 'package:dsh_app/ui/providers/provider_widgets.dart';
import 'package:dsh_app/ui/remote/ssh_host_form.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../plugins/support/fake_plugin_host.dart';
import '../shell/golden_harness.dart';
import 'support.dart';

Finder block(String label) => find.byWidgetPredicate((widget) => widget is FormFieldBlock && widget.label == label);
Finder field(String label) => find.descendant(of: block(label), matching: find.byType(TextField));

double left(WidgetTester tester, String text) => tester.getTopLeft(find.text(text)).dx;

void aligned(WidgetTester tester, String label, String message, {double? prior}) {
  expect(left(tester, message), moreOrLessEquals(left(tester, label), epsilon: 0.5));
  if (prior != null) expect(left(tester, message), moreOrLessEquals(prior, epsilon: 0.5));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pump(WidgetTester tester, Widget page, List<Override> overrides, {double scale = 2}) async {
    await tester.runAsync(loadGoldenFonts);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(600, 2400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      goldenApp(
        brightness: Brightness.light,
        overrides: overrides,
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: page,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final element in find.byType(FormFieldBlock).evaluate()) {
      final widget = element.widget as FormFieldBlock;
      final label = find.descendant(of: find.byWidget(widget), matching: find.text(widget.label));
      final input = find.descendant(of: find.byWidget(widget), matching: find.byType(TextField));
      if (input.evaluate().isNotEmpty) {
        expect(tester.getRect(label).bottom, lessThanOrEqualTo(tester.getRect(input.first).top));
      }
    }
    expect(tester.takeException(), isNull);
  }

  testWidgets('Provider key hint and error share the label’s left edge', (tester) async {
    await pump(
      tester,
      ProviderFormPage(existing: CustomProvider.fromProfile(gateway)),
      providerOverrides(sampleBackend()),
    );
    aligned(tester, 'API Key', 'Saved; leave blank to keep unchanged');
    final before = left(tester, 'Saved; leave blank to keep unchanged');
    await tester.enterText(field('API Key'), 'OPENAI_API_KEY=sk-123');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    aligned(tester, 'API Key', 'Paste only the key itself, without the variable name', prior: before);
    expect(tester.widget<TextField>(field('API Key')).decoration!.errorText, isNull);
    expect(tester.widget<TextField>(field('API Key')).decoration!.error, isA<SizedBox>());
    expect(tester.takeException(), isNull);
  });

  testWidgets('Preset ID hint and error share the label’s left edge', (tester) async {
    final carrier = FakePluginCarrier();
    carrier.handlers['agentPresets/list'] = (_) => {
      'presets': [
        {'id': 'standard', 'order': 1, 'isDefault': true},
        {'id': 'cordis', 'order': 2, 'isDefault': false},
      ],
    };
    carrier.handlers['agentPresets/read'] = (_) => {
      'agentPreset': 'standard',
      'content': File('test/features/fixtures/preset_standard.yaml').readAsStringSync(),
    };
    final client = DshClient.withCarrier(carrier);
    addTearDown(client.close);
    await pump(tester, const PresetEditorPage(), [
      activeConnectionProvider.overrideWithValue(AsyncData(fakeHost(client))),
    ]);
    aligned(tester, 'ID', 'Lowercase letters, numbers, and hyphens');
    final before = left(tester, 'Lowercase letters, numbers, and hyphens');
    await tester.tap(find.text('Start creating'));
    await tester.pumpAndSettle();
    final error = tester.widget<FormFieldBlock>(block('ID')).error;
    expect(error, isNotNull);
    aligned(tester, 'ID', error!, prior: before);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Shared SSH field component: hint and error align with the label', (tester) async {
    await pump(tester, const SshHostFormPage(), [secretStoreProvider.overrideWithValue(MemorySecretStore())]);
    aligned(tester, 'Startup command', 'If installed with nvm, enter the full path');
    final before = left(tester, 'If installed with nvm, enter the full path');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    aligned(tester, 'Host', 'Enter the host address (IP or domain)', prior: before);
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets('字号 2.0 标签完整，提示切换错误不移动（${brightness.name}）', (tester) async {
      final error = ValueNotifier<String?>(null);
      addTearDown(error.dispose);
      await tester.runAsync(loadGoldenFonts);
      await tester.pumpWidget(
        goldenApp(
          brightness: brightness,
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
              child: Scaffold(
                body: ValueListenableBuilder<String?>(
                  valueListenable: error,
                  builder: (context, value, _) => FormFieldGroup(
                    children: [
                      FormFieldBlock(
                        label: 'A very long field name and helper text that must be fully displayed',
                        helper: 'Field hint',
                        error: value,
                        child: const TextField(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      const label = 'A very long field name and helper text that must be fully displayed';
      final labelRect = tester.getRect(find.text(label));
      final inputRect = tester.getRect(find.byType(TextField));
      expect(labelRect.height, greaterThan(28));
      expect(labelRect.bottom, lessThanOrEqualTo(inputRect.top));
      aligned(tester, label, 'Field hint');
      final before = left(tester, 'Field hint');
      error.value = 'Field error';
      await tester.pumpAndSettle();
      aligned(tester, label, 'Field error', prior: before);
      expect(find.text('Field hint'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
