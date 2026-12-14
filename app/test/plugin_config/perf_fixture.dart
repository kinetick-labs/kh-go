// A long plugin form and the means to see how much of it draws again: an
// 80-field plugin with nested groups, live and reload fields, keys and
// lists ([bigEntry]); the widgets the framework builds per interaction
// ([BuildCounter], from debugOnRebuildDirtyWidget); and the numbers
// plugin_config_perf_test.dart reports with `--dart-define=PERF_REPORT=true`
// ([perfReportTests]: builds and debug-build frame times for opening the
// page, a tap, a keystroke, a group opened, the keyboard sliding in, the
// push from the bundle sheet, and what one page build computes).

import 'dart:async';

import 'package:dsh_app/l10n/l10n.dart';
import 'plugin_config_memory.dart';
import 'package:dsh_app/state/plugin_config/plugin_config_state.dart';
import 'package:dsh_app/ui/engine_settings/field_row.dart';
import 'package:dsh_app/ui/engine_settings/schema_documentation.dart';
import 'package:dsh_app/ui/engine_settings/schema_form.dart';
import 'package:dsh_app/ui/plugins/config/plugin_config_entries.dart';
import 'package:dsh_app/ui/plugins/config/plugin_config_layout.dart';
import 'package:dsh_app/ui/plugins/config/plugin_config_page.dart';
import 'package:dsh_app/ui/plugins/plugin_detail_sheet.dart';
import 'package:dsh_client/dsh_client.dart' show PluginBundle;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../engine_settings/support.dart';
import 'support.dart';

const bigNs = 'big-assistant';

/// A long plugin as a market one is written: a dozen top-level fields (a
/// live service, a key, choices, plumbing), seven groups — two of them with
/// groups of their own — about 80 fields in all.
MemoryPluginEntry bigEntry() => MemoryPluginEntry(
  ns: bigNs,
  schema: fields({
    'enabled': boolean(def: true, zh: 'Enable', en: 'Enabled', live: true),
    'provider': choice(
      ['openai', 'azure', 'deepseek', 'local', 'custom'],
      def: 'deepseek',
      zh: 'Service',
      en: 'Service',
      live: true,
    ),
    'model': str(def: 'deepseek-chat', zh: 'Model', en: 'Model', live: true),
    'apiKey': str(zh: 'API Key', en: 'API Key', role: 'secret'),
    'mode': choice(['fast', 'balanced', 'accurate'], def: 'balanced', zh: 'Mode', en: 'Mode'),
    'temperature': number(def: 0.7, min: 0, max: 2, zh: 'Temperature', en: 'Temperature'),
    'streaming': boolean(def: true, zh: 'Streaming output', en: 'Streaming'),
    'language': choice(['auto', 'zh', 'en'], def: 'auto', zh: 'Language', en: 'Language', live: true),
    'stopWords': strings(def: [], zh: 'Stop words', en: 'Stop words'),
    'systemPrompt': str(def: '', zh: 'System prompt', en: 'System prompt'),
    'requestTimeoutMs': natural(def: 30000, min: 1, zh: 'Request timeout', en: 'Request timeout'),
    'maxRetries': natural(def: 3, zh: 'Retry count', en: 'Retries'),
    'debugLog': boolean(def: false, zh: 'Debug logs', en: 'Debug log'),
    'cacheDir': str(zh: 'Cache directory', en: 'Cache directory'),
    'network': fields(
      {
        'proxyUrl': str(zh: 'Proxy', en: 'Proxy'),
        'keepAlive': boolean(def: true, zh: 'Keep-alive', en: 'Keep alive'),
        'concurrency': natural(def: 4, min: 1, zh: 'Concurrency', en: 'Concurrency'),
        'userAgent': str(def: 'dsh', zh: 'UA', en: 'User agent'),
        'endpoint': str(def: 'https://api.example.com', zh: 'Address', en: 'Endpoint'),
        'connectTimeoutMs': natural(def: 5000, min: 1, zh: 'Connection timeout', en: 'Connect timeout'),
        'readTimeoutMs': natural(def: 60000, min: 1, zh: 'Read timeout', en: 'Read timeout'),
        'retryBackoffMs': natural(def: 500, min: 1, zh: 'Retry interval', en: 'Retry backoff'),
      },
      zh: 'Network',
      en: 'Network',
    ),
    'audio': fields(
      {
        'sampleRate': choice(['16000', '24000', '48000'], def: '16000', zh: 'Sample rate', en: 'Sample rate'),
        'channels': natural(def: 1, min: 1, max: 2, zh: 'Channel', en: 'Channels'),
        'denoise': boolean(def: true, zh: 'Noise reduction', en: 'Denoise'),
        'gain': number(def: 1, min: 0, max: 4, role: 'slider', zh: 'Gain', en: 'Gain'),
        'vad': fields(
          {
            'enabled': boolean(def: true, zh: 'Voice detection', en: 'Voice detection'),
            'threshold': number(def: 0.5, min: 0, max: 1, role: 'slider', zh: 'Sensitivity', en: 'Sensitivity'),
            'minSpeechSeconds': number(def: 0.25, min: 0, zh: 'Minimum speech', en: 'Shortest speech'),
            'minSilenceSeconds': number(def: 0.5, min: 0.01, zh: 'Pause detection', en: 'Pause length'),
            'onsetPaddingSeconds': number(def: 0.3, min: 0, max: 1, zh: 'Leading silence', en: 'Lead-in'),
          },
          zh: 'Voice detection',
          en: 'Voice detection',
        ),
        'segments': fields(
          {
            'segmentSeconds': number(def: 30, min: 1, max: 120, zh: 'Segment length', en: 'Segment length'),
            'maxPending': natural(def: 4, min: 1, zh: 'Queue limit', en: 'Queue limit'),
            'overlapSeconds': number(def: 0.5, min: 0, zh: 'Overlap', en: 'Overlap'),
            'mergeShort': boolean(def: true, zh: 'Merge short sentences', en: 'Merge short'),
          },
          zh: 'Chunking',
          en: 'Segments',
        ),
      },
      zh: 'Audio',
      en: 'Audio',
    ),
    'ui': fields(
      {
        'theme': choice(['system', 'light', 'dark'], def: 'system', zh: 'Theme', en: 'Theme', live: true),
        'compact': boolean(def: false, zh: 'Compact', en: 'Compact', live: true),
        'fontScale': number(def: 1, min: 0.5, max: 2, zh: 'Font size', en: 'Font scale'),
        'showTimestamps': boolean(def: true, zh: 'Show time', en: 'Timestamps'),
        'accentColor': str(def: '#3366ff', zh: 'Accent color', en: 'Accent'),
        'avatarStyle': choice(['round', 'square', 'none', 'emoji'], def: 'round', zh: 'Avatar', en: 'Avatar'),
        'notifications': boolean(def: true, zh: 'Notifications', en: 'Notifications'),
        'sound': boolean(def: false, zh: 'Notification sound', en: 'Sound'),
      },
      zh: 'Interface',
      en: 'Interface',
    ),
    'limits': fields(
      {
        'maxInputTokens': natural(def: 32000, min: 1, zh: 'Input limit', en: 'Input limit'),
        'maxOutputTokens': natural(def: 4000, min: 1, zh: 'Output limit', en: 'Output limit'),
        'maxAudioBytes': natural(def: 4194304, min: 46, zh: 'Audio limit', en: 'Audio limit'),
        'maxResponseBytes': natural(def: 131072, min: 1, zh: 'Result limit', en: 'Result limit'),
        'maxLogBytes': natural(def: 65536, min: 1, zh: 'Log limit', en: 'Log limit'),
        'maxHistory': natural(def: 50, min: 1, zh: 'History limit', en: 'History limit'),
        'maxAttachments': natural(def: 8, min: 0, zh: 'Attachment limit', en: 'Attachments'),
        'minIntervalMs': natural(def: 100, min: 0, zh: 'Minimum interval', en: 'Shortest interval'),
      },
      zh: 'Limit',
      en: 'Limits',
    ),
    'storage': fields(
      {
        'dataRoot': str(zh: 'Data directory', en: 'Data directory', required: true),
        'modelDirectory': str(zh: 'Model directory', en: 'Model directory'),
        'tempDirectory': str(zh: 'Temp directory', en: 'Temp directory'),
        'historyFile': str(zh: 'History file', en: 'History file'),
        'exportPath': str(zh: 'Export location', en: 'Export path'),
        'keepDays': natural(def: 30, min: 1, zh: 'Retention days', en: 'Keep days'),
        'compress': boolean(def: true, zh: 'Compress', en: 'Compress'),
      },
      zh: 'Storage',
      en: 'Storage',
    ),
    'experimental': fields(
      {
        'enableBeta': boolean(def: false, zh: 'Test features', en: 'Beta features'),
        'flags': fields(
          {
            for (final (key, zh) in const [
              ('fastStart', 'Quick start'),
              ('prefetch', 'Prefetch'),
              ('parallelTools', 'Parallel tools'),
              ('memory', 'Memory'),
              ('vision', 'Vision'),
              ('autoTitle', 'Auto title'),
            ])
              key: boolean(def: false, zh: zh, en: key),
          },
          zh: 'Toggle',
          en: 'Flags',
        ),
        'sampling': fields(
          {
            'topP': number(def: 1, min: 0, max: 1, zh: 'Top P', en: 'Top P'),
            'topK': natural(def: 40, min: 1, zh: 'Top K', en: 'Top K'),
            'presencePenalty': number(def: 0, min: -2, max: 2, zh: 'Presence penalty', en: 'Presence penalty'),
            'frequencyPenalty': number(def: 0, min: -2, max: 2, zh: 'Frequency penalty', en: 'Frequency penalty'),
            'seed': natural(def: 0, zh: 'Random seed', en: 'Seed'),
          },
          zh: 'Sampling',
          en: 'Sampling',
        ),
      },
      zh: 'Experiments',
      en: 'Experimental',
    ),
    'integrations': fields(
      {
        'webhookUrl': str(zh: 'Webhook', en: 'Webhook'),
        'webhookSecret': str(zh: 'Webhook secret', en: 'Webhook secret', role: 'secret'),
        'slackChannel': str(zh: 'Slack channel', en: 'Slack channel'),
        'emailTo': str(zh: 'Email', en: 'Email'),
        'retryOnFailure': boolean(def: true, zh: 'Retry on failure', en: 'Retry on failure'),
        'events': strings(def: ['done'], zh: 'Events', en: 'Events'),
      },
      zh: 'Integration',
      en: 'Integrations',
    ),
  }),
  base: {
    'enabled': true,
    'provider': 'deepseek',
    'model': 'deepseek-chat',
    'mode': 'balanced',
    'temperature': 0.7,
    'streaming': true,
    'language': 'auto',
    'network': {'keepAlive': true, 'concurrency': 4},
    'storage': {'dataRoot': '/root/.dsh/assistant'},
  },
);

/// The bundle that brings [bigEntry] (installed from the market).
Map<String, Object?> bigBundle() => {
  'name': '@acme/dsh-big-assistant',
  'version': '2.0.0',
  'source': 'npm',
  'meta': {
    'title': {'zh': 'Big assistant', 'en': 'Big assistant'},
  },
  'enabled': true,
  'installed': true,
  'removable': true,
  'rows': [
    {'rowId': bigNs, 'moduleName': '@acme/dsh-big-assistant'},
  ],
};

/// The widgets built, by type, between [start] and [stop] (debug builds).
class BuildCounter {
  final counts = <Type, int>{};
  var total = 0;

  /// The first frame after the action, in ms (debug build: relative only).
  var frameMs = 0.0;

  void start() {
    counts.clear();
    total = 0;
    debugOnRebuildDirtyWidget = (element, _) {
      total++;
      counts.update(element.widget.runtimeType, (n) => n + 1, ifAbsent: () => 1);
    };
  }

  void stop() => debugOnRebuildDirtyWidget = null;

  int of(Type type) => counts[type] ?? 0;

  /// The field widgets: each field's tile and the view that draws it.
  int get fields => of(SchemaFieldView) + of(SecretFieldTile);

  String get summary =>
      'fields ${of(SchemaFieldView)}+${of(SecretFieldTile)} tiles ${of(SchemaFieldTile)} '
      'rows ${of(EngineFieldRow)} page ${of(PluginConfigPage)} sheet ${of(BundleSheet)} total $total '
      'frame ${frameMs.toStringAsFixed(1)} ms';
}

MemoryPluginConfigApi bigApi() => MemoryPluginConfigApi([bigEntry(), translatorEntry()]);

Future<void> openBig(WidgetTester tester, MemoryPluginConfigApi api, {double height = 844}) => pumpConfigPage(
  tester,
  const PluginConfigPage(ns: bigNs),
  api,
  height: height,
  host: FakeSettingsHost()..bundles = [...configBundles(), bigBundle()],
);

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(PluginConfigPage)));

/// What [action] and the frames after it build: [settle], or [flush] when [async] (a write in flight).
Future<BuildCounter> measure(WidgetTester tester, Future<void> Function() action, {bool async = false}) async {
  final counter = BuildCounter()..start();
  try {
    await action();
    final watch = Stopwatch()..start();
    await tester.pump();
    counter.frameMs = watch.elapsedMicroseconds / 1000;
    if (async) {
      await flush(tester);
    } else {
      await settle(tester);
    }
  } finally {
    counter.stop();
  }
  return counter;
}

/// The host that lists [bigBundle] beside the usual ones.
FakeSettingsHost bigHost() => FakeSettingsHost()..bundles = [...configBundles(), bigBundle()];

/// A button that pushes [page] as the app does (a plain page route).
Widget pushButton(Widget page) => Builder(
  builder: (context) => Center(
    child: TextButton(
      onPressed: () => unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page))),
      child: const Text('open'),
    ),
  ),
);

/// The keyboard sliding in over [frames] frames, 300 high at the end.
Future<void> slideKeyboardIn(WidgetTester tester, {int frames = 6}) async {
  for (var i = 1; i <= frames; i++) {
    tester.view.viewInsets = FakeViewPadding(bottom: 300 * 2 * i / frames);
    await tester.pump(const Duration(milliseconds: 16));
  }
  addTearDown(tester.view.resetViewInsets);
}

/// The numbers: each scenario adds its lines to [report].
void perfReportTests(List<String> report) {
  testWidgets('numbers: the page', (tester) async {
    final api = bigApi();
    final open = BuildCounter()..start();
    await openBig(tester, api);
    open.stop();
    report.add('open: ${open.summary}');

    final held = await measure(tester, () => tester.tap(find.text('Streaming output')));
    report.add('held toggle: ${held.summary}');
    final heldAgain = await measure(tester, () => tester.tap(find.text('Streaming output')));
    report.add('held toggle (again): ${heldAgain.summary}');

    final live = await measure(tester, () => tester.tap(find.text('Enable')), async: true);
    report.add('live toggle (write + refresh): ${live.summary}');

    final keyboard = await measure(tester, () => slideKeyboardIn(tester));
    report.add('keyboard slides in (6 frames): ${keyboard.summary}');
    tester.view.resetViewInsets();
    await settle(tester);

    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('Audio'), 200, scrollable: scrollable);
    await settle(tester);
    final expand = await measure(tester, () => tester.tap(find.text('Audio')));
    report.add('open group audio: ${expand.summary}');

    await tester.scrollUntilVisible(find.text('Noise reduction'), 200, scrollable: scrollable);
    await settle(tester);
    final inGroup = await measure(tester, () => tester.tap(find.text('Noise reduction')));
    report.add('held toggle in the open group: ${inGroup.summary}');

    await tester.scrollUntilVisible(find.byType(TextField), -200, scrollable: scrollable);
    await settle(tester);
    for (final text in ['m', 'ma', 'max']) {
      final key = await measure(tester, () => tester.enterText(find.byType(TextField), text));
      report.add('search "$text": ${key.summary}');
    }
  });

  testWidgets('numbers: from the bundle sheet', (tester) async {
    final api = bigApi();
    await pumpPage(
      tester,
      Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => showBundleSheet(context, PluginBundle.fromJson(bigBundle())),
            child: const Text('open'),
          ),
        ),
      ),
      overrides: configOverrides(api, host: bigHost()),
    );
    await tester.tap(find.text('open'));
    await flush(tester);
    final push = await measure(tester, () => tester.tap(find.text('Settings')), async: true);
    report.add('sheet → page: ${push.summary}');
    final held = await measure(tester, () => tester.tap(find.text('Streaming output')));
    report.add('sheet below, held toggle: ${held.summary}');
    final live = await measure(tester, () => tester.tap(find.text('Enable')), async: true);
    report.add('sheet below, live toggle: ${live.summary}');
  });

  testWidgets('numbers: a Host that reads forms one at a time, frame by frame of the push', (tester) async {
    final api = MemoryPluginConfigApi([bigEntry(), translatorEntry()], lazy: true);
    await pumpPage(
      tester,
      pushButton(const PluginConfigPage(ns: bigNs)),
      overrides: configOverrides(api, host: bigHost()),
    );
    await tester.tap(find.text('open'));
    final frames = <String>[];
    for (var i = 0; i < 22; i++) {
      final counter = BuildCounter()..start();
      final watch = Stopwatch()..start();
      await tester.pump(const Duration(milliseconds: 16));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      counter.frameMs = watch.elapsedMicroseconds / 1000;
      counter.stop();
      final route = ModalRoute.of(tester.element(find.byType(PluginConfigPage, skipOffstage: false)));
      if (counter.total > 40 || i == 0) {
        frames.add('${i * 16} ms (${route?.animation?.status.name}): ${counter.summary}');
      }
    }
    report
      ..add('lazy push, frames that built more than the transition:')
      ..addAll(frames.map((f) => '  $f'));
  });

  test('numbers: what one page build computes', () async {
    final container = ProviderContainer(overrides: configOverrides(bigApi(), host: bigHost()));
    addTearDown(container.dispose);
    final sub = container.listen(pluginConfigProvider, (_, _) {});
    addTearDown(sub.close);
    await container.read(pluginConfigProvider.future);
    for (var i = 0; i < 50 && !container.read(pluginConfigProvider).value!.isPlugin(bigNs); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final state = container.read(pluginConfigProvider).value!;
    final form = state[bigNs]!;
    double time(void Function() run, {int times = 200}) {
      for (var i = 0; i < 30; i++) {
        run();
      }
      final watch = Stopwatch()..start();
      for (var i = 0; i < times; i++) {
        run();
      }
      return watch.elapsedMicroseconds / times;
    }

    final layout = pluginConfigLayout(form);
    final settings = state.settingsFor(bigNs);
    final refs = [
      for (final s in [...layout.sections, ...layout.advanced])
        for (final f in s.fields) f.ref,
    ];
    String us(double v) => '${v.toStringAsFixed(0)} us';
    report
      ..add('fields ${layout.fieldCount}, sections ${layout.sections.length}, under Advanced ${layout.advancedCount}')
      ..add('pluginConfigLayout: ${us(time(() => pluginConfigLayout(form)))}')
      ..add('pluginConfigLayout "ma": ${us(time(() => pluginConfigLayout(form, query: 'ma')))}')
      ..add('hasPluginConfig: ${us(time(() => hasPluginConfig(state, bigNs)))}')
      ..add('schemaFormGroups: ${us(time(() => schemaFormGroups(layout.sections, settings: settings)))}')
      ..add(
        'schemaDocumentation: ${us(time(() => schemaDocumentation(form.view.schema, AppLocale.current.toLanguageTag())))}',
      )
      ..add('isLocked: ${us(time(() => settings.isLocked(bigNs)))}')
      ..add(
        'every row\'s layerOf + canWrite (x${refs.length}): ${us(time(() {
          for (final r in refs) {
            settings.layerOf(r);
            settings.canWrite(r.ns);
          }
        }))}',
      );
  });
}
