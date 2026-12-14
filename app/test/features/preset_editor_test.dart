// Agent Preset: New / Copy / Edit hand creator mode the exact bundle (a new
// conversation switched to `cordis`, one request with both files), Delete
// removes the declaring bundle; goldens (light + dark). Regenerate with
// `flutter test --update-goldens test/features/preset_editor_test.dart`.

import 'dart:io';

import 'package:dsh_app/runtime/runtime_state.dart';
import 'package:dsh_app/state/connection_state.dart';
import 'package:dsh_app/state/schedule_editor_state.dart';
import 'package:dsh_app/state/sessions_state.dart';
import 'package:dsh_app/state/settings_state.dart';
import 'package:dsh_app/ui/features/agent_presets_page.dart';
import 'package:dsh_app/ui/features/preset_editor/preset_editor_page.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../chat/support/harness.dart';
import '../plugins/support/fake_plugin_host.dart';

String _fixture(String id) => File('test/features/fixtures/preset_$id.yaml').readAsStringSync();

class _Sessions extends SessionsController {
  int creates = 0;

  @override
  Future<List<SessionSummary>> build() async => const [];

  @override
  Future<String> createForConnection(
    HostConnection conn, {
    required bool Function() isCurrent,
    bool autoApprove = true,
    String? agentPreset,
    void Function(String?, String)? onPresetFallback,
  }) async {
    creates++;
    return 'new-1';
  }

  @override
  Future<void> refresh() async {}
}

class _Settings extends SettingsController {
  @override
  AppSettings build() => const AppSettings(loaded: true);
}

class _Current extends CurrentSessionController {
  @override
  String? build() => null;
}

const _reviewBundle = {
  'name': '@local/dsh-preset-review',
  'official': false,
  'availability': 'profile',
  'enabled': true,
  'installed': true,
  'optional': false,
  'removable': true,
  'rows': [
    {'rowId': 'preset-review', 'moduleName': '@deepseek-ai/dsh-agent-preset'},
  ],
  'overrides': <Object?>[],
};

void main() {
  setUpAll(loadTestFonts);

  late FakePluginCarrier carrier;
  late DshClient client;
  late _Sessions sessions;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    carrier = FakePluginCarrier();
    client = DshClient.withCarrier(carrier);
    sessions = _Sessions();
    carrier.handlers['agentPresets/list'] = (_) => {
      'presets': [
        {'id': 'standard', 'order': 1, 'isDefault': true},
        {'id': 'ptc', 'order': 2, 'isDefault': false},
        {'id': 'minimal', 'order': 3, 'isDefault': false},
        {'id': 'cordis', 'order': 4, 'isDefault': false},
        {'id': 'review', 'order': 10, 'isDefault': false, 'name': 'Code Review', 'description': 'Review changes read-only'},
      ],
    };
    carrier.handlers['agentPresets/read'] = (args) {
      final id = args['agentPreset']! as String;
      return {'agentPreset': id, 'content': _fixture(id == 'review' ? 'standard' : id)};
    };
    carrier.handlers['pluginManager/listBundles'] = (_) => [_reviewBundle];
    carrier.handlers['agentPresets/select'] = (args) => args['agentPreset'];
    carrier.handlers['session/prompt'] = (_) => {'accepted': true};
  });
  tearDown(() => client.close());

  List<Override> overrides() => [
    activeConnectionProvider.overrideWithValue(AsyncData(fakeHost(client))),
    sessionsProvider.overrideWith(() => sessions),
    currentSessionProvider.overrideWith(_Current.new),
    settingsProvider.overrideWith(_Settings.new),
    localRuntimeProvider.overrideWith(StaticRuntime.new),
    deviceTimeZoneProvider.overrideWith((ref) async => 'Asia/Shanghai'),
  ];

  Future<void> pump(WidgetTester tester, Widget page, {Brightness brightness = Brightness.light}) async {
    usePhoneView(tester);
    await tester.pumpWidget(testApp(page, brightness: brightness, overrides: overrides()));
    await pumpFrames(tester, 8);
  }

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);
    await Scrollable.ensureVisible(tester.element(finder), alignment: 0.4);
    await pumpFrames(tester);
    // Clear of the pinned bottom bar.
    if (tester.getCenter(finder).dy > 600) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -240));
      await tester.pumpAndSettle();
    }
  }

  String sentText() {
    final request = carrier.argsOf('session/prompt').single['request']! as Map;
    return ((request['content']! as List).single as Map)['text']! as String;
  }

  for (final description in <String?>['Saved custom preset', null]) {
    testWidgets('loading diagnostic is visible with description=$description', (tester) async {
      const broken = 'Cannot resolve @deepseek-ai/dsh-tool-subagent-control/list-agents';
      carrier.handlers['agentPresets/list'] = (_) => {
        'presets': [
          {'id': 'review', 'name': 'Broken preset', 'description': description, 'broken': broken},
        ],
      };
      await pump(tester, const AgentPresetsPage());
      await tester.tap(find.text('Broken preset'));
      await tester.pumpAndSettle();
      expect(find.text(broken), findsOneWidget);
      await tester.tap(find.text('Set as default for new conversations'));
      await tester.pumpAndSettle();
      expect(carrier.argsOf('settings/update'), isEmpty);
    });
  }

  testWidgets('healthy preset keeps its description', (tester) async {
    carrier.handlers['agentPresets/list'] = (_) => {
      'presets': [
        {'id': 'review', 'name': 'Healthy preset', 'description': 'Saved custom preset'},
      ],
    };
    await pump(tester, const AgentPresetsPage());
    await tester.tap(find.text('Healthy preset'));
    await tester.pumpAndSettle();
    // The list row shows the description too; look inside the sheet only.
    expect(
      find.descendant(of: find.byType(BottomSheet), matching: find.text('Saved custom preset')),
      findsOneWidget,
    );
  });

  testWidgets('New: creator mode gets the bundle, the chat opens', (tester) async {
    await pump(tester, const AgentPresetsPage());
    await tester.tap(find.byTooltip('New'));
    await tester.pumpAndSettle();
    expect(find.text('New agent preset'), findsWidgets);

    await tester.enterText(find.widgetWithText(TextField, 'For example: Code Review'), 'Code Review');
    await pumpFrames(tester);
    expect(find.widgetWithText(TextField, 'code-review'), findsOneWidget, reason: 'id follows the name');
    await tester.enterText(find.widgetWithText(TextField, 'Describe in one sentence what it is good for'), 'Review changes read-only');
    await tester.enterText(
      find.widgetWithText(TextField, 'You are a coding agent powered by the {{model}} model.'),
      'You are a code reviewer; read only, do not modify.',
    );
    await reveal(tester, find.text('Web search and reading tools'));
    await tester.tap(find.text('Web search and reading tools'));
    await pumpFrames(tester);

    await tester.tap(find.text('Start creating'));
    await tester.pumpAndSettle();

    expect(sessions.creates, 1);
    expect(carrier.argsOf('agentPresets/select').single, {'agentId': 'new-1', 'agentPreset': 'cordis'});
    final text = sentText();
    expect(text, startsWith('Create agent preset Code Review (code-review): write these two files in the workspace (content as-is)'));
    expect(text, contains('"name": "@local/dsh-preset-code-review"'));
    expect(text, contains('    - id: preset-code-review\n'));
    expect(text, contains('        description: "只读审查改动"\n        order: 11\n'));
    expect(
      text,
      contains(
        '          - id: tool-web\n            name: \'@deepseek-ai/dsh-tool-web\'\n            disabled: true\n',
      ),
    );
    expect(text, contains('prefix: ’You are a code reviewer; read only, do not modify.’'));
    expect(find.byType(PresetEditorPage), findsNothing, reason: 'back to the chat');
    final container = ProviderScope.containerOf(tester.element(find.byType(AgentPresetsPage)));
    expect(container.read(currentSessionProvider), 'new-1');
  });

  testWidgets('Copy: a free id and the source composition', (tester) async {
    await pump(tester, const AgentPresetsPage());
    await tester.tap(find.text('PTC mode'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Duplicate as new preset'));
    await tester.pumpAndSettle();
    expect(find.text('Duplicate agent preset'), findsWidgets);
    expect(find.widgetWithText(TextField, 'PTC mode copy'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'ptc-copy'), findsOneWidget);
    expect(find.text('Based on'), findsNothing);
    expect((carrier.argsOf('agentPresets/read').last)['agentPreset'], 'ptc');
  });

  testWidgets('Identifier already taken is flagged in place', (tester) async {
    await pump(tester, const PresetEditorPage());
    await tester.enterText(find.widgetWithText(TextField, 'For example: Code Review'), 'Review');
    await pumpFrames(tester);
    await tester.enterText(find.widgetWithText(TextField, 'review-2'), 'review');
    await tester.tap(find.text('Start creating'));
    await tester.pumpAndSettle();
    expect(find.text('This identifier is already in use'), findsOneWidget);
    expect(carrier.argsOf('session/prompt'), isEmpty);
  });

  testWidgets('custom preset: Edit replaces its bundle, Delete removes it', (tester) async {
    carrier.handlers['pluginManager/removeBundle'] = (_) => {'changed': true, 'application': 'applied'};
    await pump(tester, const AgentPresetsPage());
    await tester.tap(find.text('Code Review'));
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Edit agent preset'), findsWidgets);
    final id = tester.widget<TextField>(find.widgetWithText(TextField, 'review'));
    expect(id.enabled, isFalse);
    await tester.tap(find.text('Start update'));
    await tester.pumpAndSettle();
    final text = sentText();
    expect(text, startsWith('Update agent preset Code Review (review)'));
    expect(text, contains('First remove bundle `@local/dsh-preset-review`, then use install_bundle to install the `dsh-preset-review` directory'));
    expect(text, contains('        order: 10\n'));
  });

  testWidgets('Delete asks, then removes the declaring bundle', (tester) async {
    carrier.handlers['pluginManager/removeBundle'] = (_) => {'changed': true, 'application': 'applied'};
    await pump(tester, const AgentPresetsPage());
    await tester.tap(find.text('Code Review'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete Code Review?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(carrier.argsOf('pluginManager/removeBundle').single, {'name': '@local/dsh-preset-review'});
    expect(find.text('Deleted'), findsOneWidget);
  });

  testWidgets('built-in presets offer no Edit / Delete', (tester) async {
    await pump(tester, const AgentPresetsPage());
    await tester.tap(find.text('Standard mode'));
    await tester.pumpAndSettle();
    expect(find.text('Duplicate as new preset'), findsOneWidget);
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Delete'), findsNothing);
  });

  for (final brightness in Brightness.values) {
    final mode = brightness == Brightness.dark ? 'dark' : 'light';
    group('goldens ($mode)', () {
      testWidgets('new preset', (tester) async {
        await pump(tester, const PresetEditorPage(), brightness: brightness);
        await tester.enterText(find.widgetWithText(TextField, 'For example: Code Review'), 'Code Review');
        await tester.enterText(find.widgetWithText(TextField, 'Describe in one sentence what it is good for'), 'Review changes read-only and list issues one by one');
        FocusManager.instance.primaryFocus?.unfocus();
        await pumpFrames(tester);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/preset_editor_new_$mode.png'));
      });

      testWidgets('tool switches', (tester) async {
        await pump(tester, const PresetEditorPage(), brightness: brightness);
        await reveal(tester, find.text('File search tool'));
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/preset_editor_tools_$mode.png'));
      });

      testWidgets('custom preset sheet', (tester) async {
        await pump(tester, const AgentPresetsPage(), brightness: brightness);
        await tester.tap(find.text('Code Review'));
        await tester.pumpAndSettle();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/preset_sheet_custom_$mode.png'));
      });
    });
  }
}
