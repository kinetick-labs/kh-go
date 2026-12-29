// 投稿 page: every step it can show, driven by the real workshop controllers
// over the state layer's own fakes (no network, no files).

import 'dart:async';
import 'dart:typed_data';

import 'package:kh_app/state/workshop_account_state.dart';
import 'package:kh_app/l10n/l10n.dart';
import 'package:kh_app/state/attachments.dart' show formatBytes;
import 'package:kh_app/state/workshop_auth_state.dart';
import 'package:kh_app/state/workshop_dependencies.dart';
import 'package:kh_app/state/workshop_preferences.dart';
import 'package:kh_app/state/workshop_publication.dart';
import 'package:kh_app/state/workshop_publish_sources.dart';
import 'package:kh_app/state/workshop_publish_state.dart';
import 'package:kh_app/themes/theme_pack.dart';
import 'package:kh_app/ui/workshop/workshop_auto_cover.dart';
import 'package:kh_app/ui/workshop/workshop_publish_page.dart';
import 'package:kh_app/ui/workshop/workshop_publish_preview.dart';
import 'package:kh_app/ui/common/list_page_row.dart';
import 'package:kh_app/ui/workshop/workshop_publish_text.dart';
import 'package:kh_app/workshop/workshop_models.dart';
import 'package:kh_app/workshop/workshop_preview.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../shell/golden_harness.dart' show goldenApp;
import '../../state/workshop_auth_test_support.dart';
import '../../state/workshop_publish_test_support.dart';
import '../../workshop/support.dart' show workshopCaps, workshopPng;

const _companion = WorkshopPublishSource(kind: 'companion', localId: 'companion');
const _theme = WorkshopPublishSource(kind: 'theme', localId: 'user-buddy', name: 'Buddy');

/// The page's world: a signed-in GitHub account that has already agreed to
/// the disclosure, a workshop that takes uploads, one pet to send.
class _World {
  _World({WorkshopAccountState? account, this.recovery}) : account = account ?? authSignedIn();

  final events = <String>[];
  final WorkshopAccountState account;

  /// With a range, the phone's record can be let go, and that is how much
  /// goes. Without one the preferences cannot do it at all.
  final WorkshopPendingAbandonRange? recovery;
  late final PublishPreferences preferences = recovery == null
      ? PublishPreferences(events)
      : _RecoveryPreferences(events, recovery!);
  _RecoveryPreferences get journal => preferences as _RecoveryPreferences;

  /// What the cover picker hands back after local normalization.
  Future<Uint8List?> Function()? pickCover;
  ValueChanged<Uint8List?>? finishAutoCover;
  bool generateCover = false;
  late final client = PublishClient(events);
  late final drafts = PublishDrafts(events);
  List<WorkshopPublishSource> sources = [publishSource];
  Future<WorkshopPublishSources> Function()? loadSources;
  Map<String, WorkshopException> issues = {};
  WorkshopPublishController Function()? publisher;
  int ids = 0;

  /// [previews]: the pictures this workshop takes with a submission; null
  /// for a workshop from before there were any.
  void capabilities({bool uploads = true, bool companion = true, List<String>? previews}) =>
      client.value = WorkshopCapabilities.fromJson({
        ...workshopCaps(uploads: uploads, companion: companion, account: authAccount.toString()),
        'kinds': ['pet', 'theme'],
        if (previews != null)
          'preview': {
            'schema': 1,
            'format': 'png',
            'maxWidth': workshopPreviewSide,
            'maxHeight': workshopPreviewSide,
            'maxPixels': workshopPreviewPixels,
            'maxBytes': workshopPreviewBytes,
            'sources': previews,
          },
      });

  List<Override> get overrides => [
    workshopAccountProvider.overrideWith(() => AuthAccountController(account)),
    workshopClientProvider.overrideWith((ref) async => client),
    workshopPreferencesProvider.overrideWithValue(preferences),
    workshopPrepareDraftProvider.overrideWithValue(drafts.prepare),
    workshopRestoreDraftProvider.overrideWithValue(drafts.restore),
    workshopRequestIdProvider.overrideWithValue(() => (++ids).toRadixString(16).padLeft(32, '0')),
    workshopSourcesLoaderProvider.overrideWithValue(
      loadSources ?? (() async => WorkshopPublishSources(values: sources, issues: issues)),
    ),
    workshopAutoCoverBuilderProvider.overrideWithValue((source, onResult) {
      if (generateCover) {
        finishAutoCover = onResult;
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) => onResult(null));
      }
      return const SizedBox.shrink();
    }),
    workshopCoverPickerProvider.overrideWithValue(() async {
      final bytes = pickCover == null ? null : await pickCover!();
      if (bytes == null) return null;
      return workshopReadCover(Stream.value(bytes), length: bytes.length);
    }),
    if (publisher case final publisher?) workshopPublishProvider.overrideWith(publisher),
  ];
}

class _FailingFilePicker extends FilePickerPlatform {
  int picks = 0;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    if (++picks == 1) throw StateError('Picker could not open');
    return null;
  }
}

class _RecoverySnapshot implements WorkshopPendingRecoverySnapshot {
  const _RecoverySnapshot(this.scope, this.range);

  final String scope;
  @override
  final WorkshopPendingAbandonRange range;
}

/// The publish fake with the recovery seam scripted over it: which range it
/// offers, and what letting go removes.
class _RecoveryPreferences extends PublishPreferences implements WorkshopPendingRecoveryStore {
  _RecoveryPreferences(super.events, this.range);

  final WorkshopPendingAbandonRange range;
  final abandoned = <WorkshopPendingRecoverySnapshot>[];
  Future<void> Function()? abandoning;

  @override
  Future<WorkshopPendingRecoverySnapshot> pendingRecovery(String scope) async => _RecoverySnapshot(scope, range);

  @override
  Future<void> abandonPendingRecovery(WorkshopPendingRecoverySnapshot snapshot) async {
    if (abandoning != null) await abandoning!();
    abandoned.add(snapshot);
    if (range == WorkshopPendingAbandonRange.allLocalAccounts) {
      pending.clear();
    } else {
      pending.remove((snapshot as _RecoverySnapshot).scope);
    }
    reading = null;
    clearing = null;
  }
}

class _Opener extends StatelessWidget {
  const _Opener({this.onReturn});

  final ValueChanged<bool?>? onReturn;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () async {
          final openMine = await WorkshopPublishPage.open(context);
          onReturn?.call(openMine);
        },
        child: const Text('open'),
      ),
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Lets a brief notice run out, so no timer outlives the test.
Future<void> _clearNotice(WidgetTester tester) => tester.pump(const Duration(seconds: 4));

Future<void> _open(
  WidgetTester tester,
  _World world, {
  Size size = const Size(390, 1800),
  double textScale = 1,
  ValueChanged<bool?>? onReturn,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    goldenApp(home: _Opener(onReturn: onReturn), brightness: Brightness.light, overrides: world.overrides),
  );
  await tester.tap(find.text('open'));
  await _settle(tester);
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(WorkshopPublishPage)));

/// Nothing on screen may be a stable code or an exception's own text.
void _expectWords(WidgetTester tester) {
  for (final text in tester.widgetList<Text>(find.byType(Text))) {
    final shown = text.data ?? text.textSpan?.toPlainText() ?? '';
    expect(shown, isNot(contains('workshop_')), reason: 'a code reached the screen: $shown');
    expect(shown, isNot(contains('Exception')), reason: 'an exception reached the screen: $shown');
  }
}

Finder _field(String name) => find.byKey(ValueKey('workshop-publish-$name'));

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder, warnIfMissed: false);
  await _settle(tester);
}

Future<void> _tapCover(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.runAsync(() async {
    await tester.tap(finder, warnIfMissed: false);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  });
  await _settle(tester);
}

/// Picks the pet and fills in what its own defaults leave empty.
Future<void> _fillForm(WidgetTester tester) async {
  await _tapVisible(tester, find.text('Cat'));
  await tester.enterText(_field('title-zh'), '小猫');
  await tester.enterText(_field('id'), 'cat');
  await tester.enterText(_field('author'), 'Author');
  await tester.enterText(_field('source'), 'https://source.example/cat');
  await tester.pump();
  await _tapVisible(tester, find.text('CC0-1.0'));
}

/// From the sources list to the packed result with the rights box ticked.
Future<void> _toReview(WidgetTester tester) async {
  await _fillForm(tester);
  await tester.tap(find.text('Next'));
  await _settle(tester);
  await _tapVisible(tester, find.byKey(const ValueKey('workshop-publish-rights')));
}

/// Picks the theme and fills in everything: it has no defaults.
Future<void> _fillTheme(WidgetTester tester) async {
  await _tapVisible(tester, find.text('Buddy'));
  await tester.enterText(_field('title-zh'), '小伙伴');
  await tester.enterText(_field('title-en'), 'Buddy');
  await tester.enterText(_field('id'), 'buddy');
  await tester.enterText(_field('author'), 'Author');
  await tester.enterText(_field('source'), 'https://source.example/buddy');
  await tester.pump();
  await _tapVisible(tester, find.text('CC0-1.0'));
}

/// A submission sent with no answer: the unfinished step, result unknown.
Future<void> _toUnknown(WidgetTester tester, _World world) async {
  world.client.creating = (_) async => throw const WorkshopException('workshop_timeout', resultUnknown: true);
  await _toReview(tester);
  await tester.tap(find.widgetWithText(FilledButton, 'Submit'));
  await _settle(tester);
}

const _bothPreviews = ['pet-idle', 'theme-preview'];
final _previewSwitch = find.byKey(const ValueKey('workshop-publish-preview-switch'));
final _letGo = find.widgetWithText(TextButton, 'Let go of this record');
final _letGoDialog = find.byType(AlertDialog);

WorkshopPublishState _publish(WidgetTester tester) => _container(tester).read(workshopPublishProvider);

/// After a record was let go, nothing may say the submission was cancelled
/// or failed: only the phone's record went.
void _expectNoCancelClaim(WidgetTester tester) {
  for (final text in tester.widgetList<Text>(find.byType(Text))) {
    final shown = text.data ?? text.textSpan?.toPlainText() ?? '';
    for (final claim in ['Cancel', 'Failed', 'Undo', '作废']) {
      expect(shown, isNot(contains(claim)), reason: 'reads as a cancelled submission: $shown');
    }
  }
}

void main() {
  group('gates', () {
    testWidgets('uploads off: says so, and asks for nothing', (tester) async {
      final world = _World(account: authSignedOut)..capabilities(uploads: false);
      await _open(tester, world);

      expect(find.text('The Workshop isn\'t taking submissions right now'), findsOneWidget);
      expect(find.text('Sign in with GitHub'), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
      _expectWords(tester);
    });

    testWidgets('signed out: one line why, and the GitHub sign-in sheet', (tester) async {
      final world = _World(account: authSignedOut);
      await _open(tester, world);

      expect(find.text('Sign in with GitHub first'), findsOneWidget);
      expect(find.text('The Workshop uses your GitHub account to know who is submitting.'), findsOneWidget);
      expect(world.preferences.reads, 0);

      await tester.tap(find.text('Sign in with GitHub'));
      await _settle(tester);
      // The device-flow sheet shows the code to type on GitHub.
      expect(find.text('TEST-CODE'), findsOneWidget);
    });

    testWidgets('the workshop cannot be reached: the reason in words and a retry', (tester) async {
      final world = _World();
      world.client.readCapabilities = () async => throw const WorkshopException('workshop_network');
      await _open(tester, world);

      expect(find.text('The Workshop can\'t be opened right now'), findsOneWidget);
      expect(find.text('No connection. Try again later.'), findsOneWidget);
      _expectWords(tester);

      world.client.readCapabilities = null;
      await tester.tap(find.text('Retry'));
      await _settle(tester);
      expect(find.text('Choose what to submit'), findsOneWidget);
    });

    testWidgets('no account profile yet: nothing is read or started', (tester) async {
      final world = _World(account: authSignedIn(userId: null));
      await _open(tester, world);

      expect(find.text('Couldn\'t read your GitHub account yet'), findsOneWidget);
      expect(world.preferences.reads, 0);
      expect(find.text('Choose what to submit'), findsNothing);
    });
  });

  group('credential disclosure', () {
    testWidgets('shows both addresses before anything is read or sent', (tester) async {
      final world = _World()..preferences.accepted.clear();
      await _open(tester, world);

      expect(find.text('Let the Workshop confirm your GitHub identity'), findsOneWidget);
      expect(find.textContaining('GitHub sign-in credential'), findsOneWidget);
      expect(find.text(authWorker.host), findsOneWidget);
      expect(find.text(authAccount.host), findsOneWidget);
      expect(find.text('Agree and continue'), findsOneWidget);
      expect(find.text('Not now'), findsOneWidget);
      expect(world.preferences.reads, 0);
      expect(world.preferences.writes, 0);
      expect(world.events, isEmpty);
      _expectWords(tester);
    });

    testWidgets('agreeing saves the pair and only then looks for an unfinished submission', (tester) async {
      final world = _World()..preferences.accepted.clear();
      await _open(tester, world);

      await tester.tap(find.text('Agree and continue'));
      await _settle(tester);

      expect(world.preferences.writes, 1);
      expect(world.preferences.accepted, {world.preferences.pair(authWorker, authAccount)});
      expect(world.events, ['read-pending']);
      expect(find.text('Choose what to submit'), findsOneWidget);
    });

    testWidgets('「暂不」 leaves the page and agrees to nothing', (tester) async {
      final world = _World()..preferences.accepted.clear();
      await _open(tester, world);

      await tester.tap(find.text('Not now'));
      await _settle(tester);

      expect(find.byType(WorkshopPublishPage), findsNothing);
      expect(world.preferences.writes, 0);
    });

    testWidgets('a stale confirmation is not taken: the offer is shown again', (tester) async {
      final world = _World()..preferences.accepted.clear();
      await _open(tester, world);

      // The sources are being read again while the old offer is still up.
      final gate = Completer<WorkshopCapabilities>();
      world.client.readCapabilities = () => gate.future;
      final refresh = _container(tester).read(workshopAccessProvider.notifier).refresh();
      await tester.pump();
      await tester.tap(find.text('Agree and continue'));
      await tester.pump();

      expect(world.preferences.writes, 0);
      expect(find.text('The addresses just changed. Please confirm the ones shown now.'), findsOneWidget);
      expect(find.text('Agree and continue'), findsOneWidget);
      _expectWords(tester);

      gate.complete(world.client.value);
      await refresh;
      await _settle(tester);
      expect(find.text('The addresses just changed. Please confirm the ones shown now.'), findsNothing);
      await tester.tap(find.text('Agree and continue'));
      await _settle(tester);
      expect(world.preferences.writes, 1);
      expect(find.text('Choose what to submit'), findsOneWidget);
    });

    testWidgets('a consent that could not be saved is said to be for now only', (tester) async {
      final world = _World()..preferences.accepted.clear();
      world.preferences.writeDisclosure = (_, _) async => throw StateError('disk');
      await _open(tester, world);

      await tester.tap(find.text('Agree and continue'));
      await _settle(tester);

      expect(find.text('Your consent counts for now, but it couldn\'t be saved on this phone. You may be asked again.'), findsOneWidget);
      expect(find.text('Choose what to submit'), findsOneWidget);
      _expectWords(tester);
    });
  });

  group('unfinished submission check', () {
    testWidgets('a record that cannot be read blocks a new submission', (tester) async {
      final world = _World();
      world.preferences.reading = (_) async => throw const WorkshopException('workshop_preferences');
      await _open(tester, world);

      expect(find.text('Couldn\'t read the record of your last submission'), findsOneWidget);
      expect(find.text('Choose what to submit'), findsNothing);
      expect(world.preferences.reads, 1, reason: 'asked once, not on every build');
      _expectWords(tester);

      world.preferences.reading = null;
      await tester.tap(find.text('Retry'));
      await _settle(tester);
      expect(world.preferences.reads, 2);
      expect(find.text('Choose what to submit'), findsOneWidget);
    });

    testWidgets('one left from before is shown instead of the form, and continues as the same request', (tester) async {
      final world = _World();
      world.client.creating = (_) async => throw const WorkshopException('workshop_network');
      await _open(tester, world);
      await _toReview(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Submit'));
      await _settle(tester);
      final first = world.client.creates.single.requestId;

      // The app is opened again: same phone record, new controllers.
      await tester.pumpWidget(const SizedBox.shrink());
      world.client.creating = null;
      await _open(tester, world);

      expect(find.text('One submission isn\'t finished'), findsOneWidget);
      expect(find.text('Cat'), findsOneWidget);
      expect(find.text('Choose what to submit'), findsNothing);
      expect(find.text('Next'), findsNothing);
      expect(world.client.creates, hasLength(1), reason: 'restoring sends nothing');

      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await _settle(tester);
      expect(world.client.creates, hasLength(2));
      expect(world.client.creates.last.requestId, first);
      expect(find.text('Sent to the Workshop, waiting for review'), findsOneWidget);
    });
  });

  group('source and form', () {
    testWidgets('reopening submission reloads the newly saved local theme', (tester) async {
      final world = _World()..capabilities();
      await _open(tester, world);
      expect(find.text('New theme'), findsNothing);
      await _tapVisible(tester, find.byTooltip('Back'));
      world.sources = [const WorkshopPublishSource(kind: 'theme', localId: 'user-new-theme', name: 'New theme')];
      await _tapVisible(tester, find.text('open'));

      await _tapVisible(tester, find.text('New theme'));
      expect(_publish(tester).source?.kind, 'theme');
      expect(tester.widget<TextField>(_field('title-en')).controller!.text, 'New theme');
      expect(world.client.creates, isEmpty);
    });

    testWidgets('ZIP picker is usable while sources load and can be retried after a picker error', (tester) async {
      final original = FilePickerPlatform.instance;
      final picker = _FailingFilePicker();
      FilePickerPlatform.instance = picker;
      addTearDown(() => FilePickerPlatform.instance = original);
      final loading = Completer<WorkshopPublishSources>();
      final world = _World()..loadSources = () => loading.future;
      await _open(tester, world);

      final chooseFile = find.text('Choose a file');
      expect(find.text('A theme or pet ZIP; no need to import it first'), findsOneWidget);
      await _tapVisible(tester, chooseFile);
      expect(find.text('Couldn\'t read or write files on this phone.'), findsOneWidget);
      await _tapVisible(tester, chooseFile);
      expect(picker.picks, 2);
      loading.complete(WorkshopPublishSources(issues: {'theme': const WorkshopException('workshop_storage')}));
      await _settle(tester);
      expect(find.text('Couldn\'t read the theme packs on this phone.'), findsOneWidget);
      expect(chooseFile, findsOneWidget);
      await _clearNotice(tester);
    });
    testWidgets('lists what can be sent, and why something cannot', (tester) async {
      final world = _World()
        ..capabilities()
        ..sources = [publishSource, _companion];
      await _open(tester, world);

      expect(find.text('Cat'), findsOneWidget);
      expect(find.text('Pixel pets'), findsOneWidget);
      expect(find.text('companion'), findsOneWidget);
      expect(find.textContaining('This app version doesn’t support this item type.'), findsOneWidget);
      _expectWords(tester);

      await tester.tap(find.text('companion'));
      await _settle(tester);
      expect(find.text('Next'), findsNothing, reason: 'a source the workshop will not take is not picked');
    });

    testWidgets('no companion on the phone is a quiet line, not an error', (tester) async {
      final world = _World()..issues = {'theme': const WorkshopException('workshop_storage')};
      await _open(tester, world);

      expect(find.textContaining('Couldn\'t read the theme packs on this phone.'), findsOneWidget);
      _expectWords(tester);
    });

    testWidgets('a refused pick is said and nothing changes', (tester) async {
      final world = _World()..publisher = _RefusingPublisher.new;
      await _open(tester, world);

      await tester.tap(find.text('Cat'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('The previous step is still running. One moment.'), findsOneWidget);
      expect(find.text('Choose what to submit'), findsOneWidget);
      expect(find.text('Next'), findsNothing);
      await _clearNotice(tester);
    });

    testWidgets('field problems are words under the field, and nothing is packed', (tester) async {
      final world = _World();
      await _open(tester, world);
      await tester.tap(find.text('Cat'));
      await _settle(tester);

      // The pet's own name is filled in; the rest is the person's to give.
      expect(tester.widget<TextField>(_field('title-en')).controller!.text, 'Cat');
      expect(tester.widget<TextField>(_field('id')).controller!.text, 'cat');
      await tester.enterText(_field('title-zh'), '');
      await tester.enterText(_field('id'), 'My Cat');
      await tester.enterText(_field('version'), 'one');
      await tester.tap(find.text('Next'));
      await _settle(tester);

      // Left empty is filled in (the other name, the account, 作者授权); only
      // what was typed wrong is said.
      expect(find.text('Enter a name, up to 120 characters'), findsNothing);
      expect(find.text('Lowercase letters, digits and hyphens only, up to 40 characters'), findsOneWidget);
      expect(find.text('Write a version like 1.0.0'), findsOneWidget);
      expect(find.text('Enter an author, up to 256 characters'), findsNothing);
      expect(find.text('Choose a license'), findsNothing);
      expect(find.text('Enter a link starting with https://'), findsNothing);
      expect(world.events, ['read-pending']);
      expect(tester.widget<TextField>(_field('version')).controller!.text, 'one', reason: 'what was typed stays');
      _expectWords(tester);

      // Mending a field takes its line away.
      await tester.enterText(_field('version'), '1.2.0');
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Write a version like 1.0.0'), findsNothing);
    });

    testWidgets('a line break typed or pasted into the description becomes a space', (tester) async {
      final world = _World();
      await _open(tester, world);
      await _fillForm(tester);
      await tester.enterText(_field('description'), '一只猫\n会打哈欠');
      await tester.pump();
      expect(tester.widget<TextField>(_field('description')).controller!.text, '一只猫 会打哈欠');

      await tester.tap(find.text('Next'));
      await _settle(tester);
      expect(world.events, contains('prepare'));
      _expectWords(tester);
    });

    testWidgets('leaving with unsent edits asks first', (tester) async {
      final world = _World();
      await _open(tester, world);
      await tester.tap(find.text('Cat'));
      await _settle(tester);
      await tester.enterText(_field('author'), 'Someone');
      await tester.pump();

      await tester.tap(find.byTooltip('Back'));
      await _settle(tester);
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await _settle(tester);
      expect(find.byType(WorkshopPublishPage), findsOneWidget);

      await tester.tap(find.byTooltip('Back'));
      await _settle(tester);
      await tester.tap(find.text('Discard'));
      await _settle(tester);
      expect(find.byType(WorkshopPublishPage), findsNothing);
    });

    testWidgets('a packing failure stays on the form, in words', (tester) async {
      final world = _World();
      world.drafts.beforeReturn = (_) async => throw const WorkshopException('workshop_storage');
      await _open(tester, world);
      await _fillForm(tester);
      await tester.tap(find.text('Next'));
      await _settle(tester);

      expect(find.text('Couldn\'t read or write files on this phone.'), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);
      expect(world.client.creates, isEmpty);
      _expectWords(tester);
    });
  });

  group('submit', () {
    testWidgets('the packed result is shown, and 「投稿」 needs the rights tick', (tester) async {
      final world = _World();
      bool? openMine;
      await _open(tester, world, onReturn: (result) => openMine = result);
      await _fillForm(tester);
      await tester.tap(find.text('Next'));
      await _settle(tester);

      expect(world.events, ['read-pending', 'prepare']);
      expect(find.text('Cat'), findsOneWidget);
      expect(find.text('Files in the package'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('I confirm I have the right to share this'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Submit'));
      await _settle(tester);
      expect(find.text('Confirm that you have the right to share this first'), findsOneWidget);
      expect(world.client.creates, isEmpty);
      _expectWords(tester);

      await _tapVisible(tester, find.byKey(const ValueKey('workshop-publish-rights')));
      expect(find.text('Confirm that you have the right to share this first'), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'Submit'));
      await _settle(tester);

      expect(world.client.creates.single.rights, isTrue);
      expect(world.client.uploads, hasLength(1));
      expect(find.text('Sent to the Workshop, waiting for review'), findsOneWidget);
      _expectWords(tester);

      await tester.tap(find.text('Back to My uploads'));
      await _settle(tester);
      expect(find.byType(WorkshopPublishPage), findsNothing);
      expect(openMine, isTrue);

      // Coming back is for sending something else, not for reading it again.
      await tester.tap(find.text('open'));
      await _settle(tester);
      expect(find.text('Sent to the Workshop, waiting for review'), findsNothing);
      expect(find.text('Choose what to submit'), findsOneWidget);
      expect(world.client.creates, hasLength(1));
    });

    testWidgets('「修改资料」 goes back to the form with what was accepted', (tester) async {
      final world = _World();
      await _open(tester, world);
      await _fillForm(tester);
      await tester.tap(find.text('Next'));
      await _settle(tester);

      await _tapVisible(tester, find.text('Edit details'));
      expect(tester.widget<TextField>(_field('title-zh')).controller!.text, '小猫');
      expect(tester.widget<TextField>(_field('author')).controller!.text, 'Author');

      // Unchanged: the pack is still good, nothing is packed twice.
      await tester.tap(find.text('Next'));
      await _settle(tester);
      expect(world.drafts.preparations, 1);
      expect(find.text('Files in the package'), findsOneWidget);

      // Changed: the old pack is not what would be sent.
      await _tapVisible(tester, find.text('Edit details'));
      await tester.enterText(_field('version'), '1.1.0');
      await tester.tap(find.text('Next'));
      await _settle(tester);
      expect(world.drafts.preparations, 2);
      expect(find.text('1.1.0'), findsOneWidget);
    });

    testWidgets('a refused rights tick is said and the box stays as it was', (tester) async {
      final world = _World()..publisher = _RefusingTick.new;
      await _open(tester, world);
      await _fillForm(tester);
      await tester.tap(find.text('Next'));
      await _settle(tester);

      await tester.ensureVisible(find.byKey(const ValueKey('workshop-publish-rights')));
      await tester.tap(find.byKey(const ValueKey('workshop-publish-rights')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('The previous step is still running. One moment.'), findsOneWidget);
      expect(_container(tester).read(workshopPublishProvider).input.rightsConfirmed, isFalse);
      await _clearNotice(tester);
    });

    testWidgets('progress follows the bytes; all bytes sent is still not done', (tester) async {
      final world = _World();
      final answer = Completer<WorkshopSubmission>();
      late PublishUploadCall upload;
      world.client.uploading = (call) {
        upload = call;
        return answer.future;
      };
      await _open(tester, world);
      await _toReview(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Submit'));
      await tester.pump();
      await tester.pump();

      upload.progress!(1, 4);
      await tester.pump();
      expect(find.text('Uploading'), findsOneWidget);
      expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 0.25);
      expect(find.text('Sent to the Workshop, waiting for review'), findsNothing);

      upload.progress!(4, 4);
      await tester.pump();
      expect(find.text('All sent. Waiting for the Workshop…'), findsOneWidget);
      expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, isNull);
      expect(find.text('Sent to the Workshop, waiting for review'), findsNothing);
      expect(find.byType(FilledButton), findsNothing, reason: 'nothing to press while it is being sent');

      answer.complete(publishResult(upload.draft.metadata, id: upload.draft.id, status: WorkshopSubmissionStatus.pending));
      await _settle(tester);
      expect(find.text('Sent to the Workshop, waiting for review'), findsOneWidget);
    });

    testWidgets('an unknown result is called unknown and only the same request can be asked again', (tester) async {
      final world = _World();
      world.client.creating = (_) async => throw const WorkshopException('workshop_timeout', resultUnknown: true);
      await _open(tester, world);
      await _toReview(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Submit'));
      await _settle(tester);

      expect(find.text('Not sure whether it was sent'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Check result'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Submit'), findsNothing);
      expect(find.byType(FilledButton), findsOneWidget, reason: 'asking again is the only thing offered');
      expect(find.text('Next'), findsNothing);
      expect(find.text('Change'), findsNothing);
      expect(find.text('Retry'), findsNothing);
      _expectWords(tester);

      await tester.tap(find.widgetWithText(FilledButton, 'Check result'));
      await _settle(tester);
      expect(world.client.creates, hasLength(2));
      expect(world.client.creates.last.requestId, world.client.creates.first.requestId);
      expect(world.ids, 1, reason: 'no second request id was ever made');
      expect(find.text('Not sure whether it was sent'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Check again'), findsOneWidget);

      world.client.creating = (call) async =>
          publishResult(call.metadata, status: WorkshopSubmissionStatus.pending);
      await tester.tap(find.widgetWithText(FilledButton, 'Check again'));
      await _settle(tester);
      expect(world.client.creates.last.requestId, world.client.creates.first.requestId);
      expect(world.client.uploads, isEmpty, reason: 'it had arrived: nothing is uploaded twice');
      expect(find.text('Sent to the Workshop, waiting for review'), findsOneWidget);
    });

    testWidgets('refused before it was sent: the reason, a locked submission, and one way on', (tester) async {
      final world = _World()..sources = [publishSource, _companion];
      world.client.creating = (_) async => throw const WorkshopException('workshop_unsupported_kind');
      await _open(tester, world);
      await _toReview(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Submit'));
      await _settle(tester);

      expect(find.text('One submission isn\'t finished'), findsOneWidget);
      expect(find.textContaining('This app version doesn’t support this item type.'), findsOneWidget);
      expect(find.textContaining('Details are locked for now'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Continue'), findsOneWidget);
      expect(find.text('Change'), findsNothing);
      expect(find.text('Edit details'), findsNothing);
      expect(find.text('Choose what to submit'), findsNothing);
      _expectWords(tester);

      world.client.creating = null;
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await _settle(tester);
      expect(world.client.creates.last.requestId, world.client.creates.first.requestId);
      expect(find.text('Sent to the Workshop, waiting for review'), findsOneWidget);
    });

    testWidgets('known not to have been sent: 「回去修改」 returns to the form with what was typed', (tester) async {
      final world = _World();
      world.client.creating = (_) async =>
          throw const WorkshopException('workshop_upload_disabled', mutationNotSent: true);
      await _open(tester, world);
      await _toReview(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Submit'));
      await _settle(tester);

      expect(find.text('One submission isn\'t finished'), findsOneWidget);
      expect(find.textContaining('Not sent yet'), findsOneWidget);
      expect(find.textContaining('Details are locked for now'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Continue'), findsOneWidget);
      _expectWords(tester);

      await _tapVisible(tester, find.text('Go back and edit'));
      final publish = _container(tester).read(workshopPublishProvider);
      expect(publish.hasPending, isFalse);
      expect(world.client.creates, hasLength(1));
      expect(world.client.uploads, isEmpty);
      // The form again, with the details as they were typed.
      expect(find.text('Next'), findsOneWidget);
      expect(tester.widget<TextField>(_field('id')).controller!.text, 'cat');
      expect(find.text('One submission isn\'t finished'), findsNothing);
    });

    testWidgets('a rejected one can be sent again, with the tick taken back', (tester) async {
      final world = _World();
      world.client.creating = (call) async =>
          publishResult(call.metadata, status: WorkshopSubmissionStatus.rejected);
      await _open(tester, world);
      await _toReview(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Submit'));
      await _settle(tester);

      expect(find.text('This submission wasn\'t approved'), findsOneWidget);
      expect(find.text('Back to My uploads'), findsNothing);

      await tester.tap(find.text('Submit again'));
      await _settle(tester);
      expect(world.events.last, 'retire');
      expect(find.text('Next'), findsOneWidget);
      expect(tester.widget<TextField>(_field('id')).controller!.text, 'cat', reason: 'the details are kept');
      expect(_container(tester).read(workshopPublishProvider).input.rightsConfirmed, isFalse);
    });

    testWidgets('letting go of the old request failed: 「重试」 tries that step again, and sends nothing', (tester) async {
      final world = _World();
      world.client.creating = (call) async =>
          publishResult(call.metadata, status: WorkshopSubmissionStatus.rejected);
      await _open(tester, world);
      await _toReview(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Submit'));
      await _settle(tester);

      world.preferences.retiring = (_, _) async => throw const WorkshopException('workshop_preferences');
      await tester.tap(find.text('Submit again'));
      await _settle(tester);
      // Still the result, with the record already cleared: what failed is
      // the step after it.
      expect(find.text('This submission wasn\'t approved'), findsOneWidget);
      expect(_container(tester).read(workshopPublishProvider).hasPending, isFalse);
      expect(_container(tester).read(workshopPublishProvider).preferenceError, isNotNull);
      _expectWords(tester);
      await _clearNotice(tester);

      final creates = world.client.creates.length;
      world.preferences.retiring = null;
      await _tapVisible(tester, find.text('Retry'));
      expect(world.events.last, 'retire');
      expect(world.client.creates, hasLength(creates));
      expect(_container(tester).read(workshopPublishProvider).preferenceError, isNull);
      expect(find.text('Next'), findsOneWidget);
    });

    testWidgets('a confirmed result stays a result when the phone record could not be cleared', (tester) async {
      final world = _World();
      world.preferences.clearing = (_, _) async => throw StateError('disk');
      await _open(tester, world);
      await _toReview(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Submit'));
      await _settle(tester);

      expect(find.text('Sent to the Workshop, waiting for review'), findsOneWidget);
      expect(find.text('The result is confirmed, but the record on this phone couldn\'t be cleared.'), findsOneWidget);
      _expectWords(tester);

      world.preferences.clearing = null;
      await tester.tap(find.text('Retry'));
      await _settle(tester);
      expect(world.client.creates, hasLength(1), reason: 'clearing the record sends nothing');
      expect(find.text('The result is confirmed, but the record on this phone couldn\'t be cleared.'), findsNothing);
    });
  });

  group('preview picture', () {
    testWidgets('a pet goes with its idle frame by default, and says so before sending', (tester) async {
      final world = _World()..capabilities(previews: _bothPreviews);
      await _open(tester, world);
      await _fillForm(tester);

      expect(find.text('Preview'), findsOneWidget);
      expect(find.text('Show a preview in the Workshop'), findsOneWidget);
      expect(find.text('The first frame of the idle animation'), findsOneWidget);
      expect(tester.widget<Switch>(_previewSwitch).value, isTrue);
      expect(_publish(tester).source?.previewSource, 'pet-idle');
      expect(find.text('Cover (optional)'), findsNothing);

      await tester.tap(find.text('Next'));
      await _settle(tester);
      expect(find.text('First idle frame'), findsOneWidget);
      expect(find.text('No preview'), findsNothing);
      await _tapVisible(tester, find.byKey(const ValueKey('workshop-publish-rights')));
      await tester.tap(find.widgetWithText(FilledButton, 'Submit'));
      await _settle(tester);

      expect(world.client.creates.single.metadata.previewSource, 'pet-idle');
      expect(find.text('Sent to the Workshop, waiting for review'), findsOneWidget);
      _expectWords(tester);
    });

    testWidgets('turning the switch off sends no preview and keeps what was typed', (tester) async {
      final world = _World()..capabilities(previews: _bothPreviews);
      await _open(tester, world);
      await _fillForm(tester);

      await _tapVisible(tester, _previewSwitch);
      expect(tester.widget<Switch>(_previewSwitch).value, isFalse);
      expect(_publish(tester).source?.preview, isNull);
      // Nothing of this was handed to the state layer yet: it is the form's.
      expect(tester.widget<TextField>(_field('title-zh')).controller!.text, '小猫');
      expect(tester.widget<TextField>(_field('author')).controller!.text, 'Author');
      expect(tester.widget<TextField>(_field('source')).controller!.text, 'https://source.example/cat');

      await tester.tap(find.text('Next'));
      await _settle(tester);
      expect(find.text('No preview'), findsOneWidget);
      await _tapVisible(tester, find.byKey(const ValueKey('workshop-publish-rights')));
      await tester.tap(find.widgetWithText(FilledButton, 'Submit'));
      await _settle(tester);

      expect(world.client.creates.single.metadata.previewSource, isNull);
      expect(world.client.creates.single.metadata.toJson().containsKey('previewSource'), isFalse);
    });

    testWidgets('a change after packing drops the pack and takes the rights tick back', (tester) async {
      final world = _World()..capabilities(previews: _bothPreviews);
      await _open(tester, world);
      await _toReview(tester);
      expect(_publish(tester).input.rightsConfirmed, isTrue);

      await _tapVisible(tester, find.text('Edit details'));
      await _tapVisible(tester, _previewSwitch);
      expect(_publish(tester).preparedMetadata, isNull);
      expect(_publish(tester).input.rightsConfirmed, isFalse);
      expect(tester.widget<TextField>(_field('id')).controller!.text, 'cat');

      await tester.tap(find.text('Next'));
      await _settle(tester);
      expect(world.drafts.preparations, 2);
      expect(find.text('No preview'), findsOneWidget);
    });

    testWidgets('a workshop that takes no pictures shows no group and sets nothing', (tester) async {
      final world = _World()..sources = [publishSource, _theme];
      await _open(tester, world);
      await _fillForm(tester);

      expect(find.text('Preview'), findsNothing);
      expect(_previewSwitch, findsNothing);
      expect(_publish(tester).source?.preview, isNull);
      await tester.tap(find.text('Next'));
      await _settle(tester);
      expect(find.text('No preview'), findsOneWidget);
      expect(_publish(tester).preparedMetadata?.previewSource, isNull);
    });

    testWidgets('each kind gets its group only when the workshop takes that picture', (tester) async {
      final world = _World()
        ..capabilities(previews: ['pet-idle'])
        ..sources = [publishSource, _theme];
      await _open(tester, world);
      await _tapVisible(tester, find.text('Buddy'));

      expect(find.text('Cover (optional)'), findsNothing);
      expect(find.text('Choose a cover'), findsNothing);
      expect(find.text('Preview'), findsNothing);
      expect(_publish(tester).source?.preview, isNull);
    });

    testWidgets('an automatic cover is reviewed and stays removed once dismissed', (tester) async {
      final world = _World()
        ..capabilities(previews: _bothPreviews)
        ..sources = [_theme]
        ..generateCover = true;
      await _open(tester, world);
      await _fillTheme(tester);
      expect(find.text('Generating a cover. You can also choose your own.'), findsOneWidget);

      final png = workshopPng(48, 24);
      world.finishAutoCover!(png);
      await _settle(tester);
      expect(_publish(tester).source?.previewSource, 'theme-preview');
      expect(find.text('48×24 · ${formatBytes(png.length)}'), findsOneWidget);
      await _tapVisible(tester, find.text('Next'));
      expect(_publish(tester).preparedMetadata?.previewSource, 'theme-preview');
      expect(tester.widget<WorkshopCoverThumb>(find.byType(WorkshopCoverThumb)).bytes, same(png));

      await _tapVisible(tester, find.text('Edit details'));
      await _tapVisible(tester, find.text('Remove'));
      expect(_publish(tester).source?.preview, isNull);
      expect(find.text('Generating a cover. You can also choose your own.'), findsNothing);
    });

    testWidgets('a late generated image cannot replace a manually selected cover', (tester) async {
      final world = _World()
        ..capabilities(previews: _bothPreviews)
        ..sources = [_theme]
        ..generateCover = true
        ..pickCover = () async => workshopPng(32, 16);
      await _open(tester, world);
      await _tapVisible(tester, find.text('Buddy'));
      final finish = world.finishAutoCover!;
      await _tapCover(tester, find.text('Choose a cover'));
      final chosen = _publish(tester).source!.preview;
      expect(chosen?.width, 32);

      finish(workshopPng(48, 24));
      await _settle(tester);
      expect(_publish(tester).source?.preview, same(chosen));
    });

    testWidgets('a theme cover: the thumbnail, its size, and the packed result carries it', (tester) async {
      final png = workshopPng(32, 16);
      final world = _World()
        ..capabilities(previews: _bothPreviews)
        ..sources = [_theme]
        ..pickCover = () async => png;
      await _open(tester, world);
      await _fillTheme(tester);

      expect(find.text('Cover (optional)'), findsOneWidget);
      expect(find.text('Supports JPEG, PNG, WebP and more, resized before upload. Without one, the first letter of the name is shown.'), findsOneWidget);
      expect(find.text('Preview'), findsNothing);
      expect(_publish(tester).source?.preview, isNull, reason: 'a theme starts without a cover');

      await _tapCover(tester, find.text('Choose a cover'));
      final cover = _publish(tester).source!.preview!;
      expect(find.text('32×16 · ${formatBytes(cover.size!)}'), findsOneWidget);
      expect(tester.getSize(find.byType(WorkshopCoverThumb)), const Size(64, 64));
      expect(find.text('Replace'), findsOneWidget);
      expect(find.text('Remove'), findsOneWidget);
      expect(find.text('Choose a cover'), findsNothing);
      expect(find.textContaining('Supports JPEG, PNG, WebP'), findsNothing);
      expect(_publish(tester).source?.previewSource, 'theme-preview');
      // The form's own text is not touched by the picture.
      expect(tester.widget<TextField>(_field('id')).controller!.text, 'buddy');
      expect(tester.widget<TextField>(_field('title-zh')).controller!.text, '小伙伴');

      await tester.tap(find.text('Next'));
      await _settle(tester);
      expect(_publish(tester).preparedMetadata?.previewSource, 'theme-preview');
      expect(find.text('Preview'), findsOneWidget);
      expect(tester.getSize(find.byType(WorkshopCoverThumb)), const Size(40, 40));
      expect(find.text('No preview'), findsNothing);
      _expectWords(tester);
    });

    for (final (name, pick, words) in <(String, Future<Uint8List?> Function(), String)>[
      ('an empty file', () async => Uint8List(0), 'This image is empty or larger than 32 MB. Try another.'),
      (
        'a file over the limit, refused before it is read',
        () async => throw const WorkshopException('workshop_preview_size'),
        'This image is empty or larger than 32 MB. Try another.',
      ),
      ('not an image', () async => Uint8List.fromList([1, 2, 3, 4]), 'This image is damaged or in an unsupported format. Try another.'),
      (
        'over the source pixel limit',
        () async => throw const WorkshopException('workshop_preview_dimensions'),
        'This image has too many pixels. Shrink it and choose again.',
      ),
      ('a file that cannot be read', () async => throw StateError('gone'), 'Couldn\'t read this image. Try another.'),
    ]) {
      testWidgets('a cover that is $name is refused in words, and nothing is set', (tester) async {
        final world = _World()
          ..capabilities(previews: _bothPreviews)
          ..sources = [_theme]
          ..pickCover = pick;
        await _open(tester, world);
        await _tapVisible(tester, find.text('Buddy'));
        await _tapCover(tester, find.text('Choose a cover'));

        expect(find.text(words), findsOneWidget);
        expect(find.textContaining('Supports JPEG, PNG, WebP'), findsNothing, reason: 'the reason takes the helper line');
        expect(find.text('Choose a cover'), findsOneWidget);
        expect(find.byType(WorkshopCoverThumb), findsNothing);
        expect(_publish(tester).source?.preview, isNull);
        _expectWords(tester);
      });
    }

    testWidgets('closing the picker changes nothing', (tester) async {
      final world = _World()
        ..capabilities(previews: _bothPreviews)
        ..sources = [_theme];
      await _open(tester, world);
      await _tapVisible(tester, find.text('Buddy'));
      await _tapCover(tester, find.text('Choose a cover'));

      expect(find.text('Choose a cover'), findsOneWidget);
      expect(find.textContaining('Supports JPEG, PNG, WebP'), findsOneWidget);
      expect(_publish(tester).source?.preview, isNull);
    });

    testWidgets('「换一张」 keeps the old cover when the new one is refused; 「移除」 clears it', (tester) async {
      final png = workshopPng(32, 16);
      final world = _World()
        ..capabilities(previews: _bothPreviews)
        ..sources = [_theme]
        ..pickCover = () async => png;
      await _open(tester, world);
      await _tapVisible(tester, find.text('Buddy'));
      await _tapCover(tester, find.text('Choose a cover'));
      final first = _publish(tester).source!.preview;

      world.pickCover = () async => Uint8List.fromList([9, 9, 9]);
      await _tapCover(tester, find.text('Replace'));
      expect(find.text('This image is damaged or in an unsupported format. Try another.'), findsOneWidget);
      expect(_publish(tester).source?.preview, same(first));
      expect(find.byType(WorkshopCoverThumb), findsOneWidget);

      final other = workshopPng(8, 8);
      world.pickCover = () async => other;
      await _tapCover(tester, find.text('Replace'));
      final replacement = _publish(tester).source!.preview!;
      expect(find.text('8×8 · ${formatBytes(replacement.size!)}'), findsOneWidget);
      expect(find.text('This image is damaged or in an unsupported format. Try another.'), findsNothing);
      expect(_publish(tester).source?.preview, isNot(same(first)));

      await _tapVisible(tester, find.text('Remove'));
      expect(_publish(tester).source?.preview, isNull);
      expect(find.byType(WorkshopCoverThumb), findsNothing);
      expect(find.text('Choose a cover'), findsOneWidget);
      expect(find.textContaining('Supports JPEG, PNG, WebP'), findsOneWidget);
    });

    testWidgets('another source starts with no cover', (tester) async {
      final world = _World()
        ..capabilities(previews: _bothPreviews)
        ..sources = [publishSource, _theme]
        ..pickCover = () async => workshopPng(32, 16);
      await _open(tester, world);
      await _tapVisible(tester, find.text('Buddy'));
      await _tapCover(tester, find.text('Choose a cover'));
      expect(find.byType(WorkshopCoverThumb), findsOneWidget);

      // To the pet and back: nothing typed, so nothing to confirm.
      await _tapVisible(tester, find.text('Change'));
      await _tapVisible(tester, find.text('Cat'));
      expect(_publish(tester).source?.previewSource, 'pet-idle');
      await _tapVisible(tester, find.text('Change'));
      await _tapVisible(tester, find.text('Buddy').last);

      expect(_publish(tester).source?.kind, 'theme');
      expect(_publish(tester).source?.preview, isNull);
      expect(find.byType(WorkshopCoverThumb), findsNothing);
      expect(find.text('Choose a cover'), findsOneWidget);
    });

    testWidgets('a refused preview change is a notice, and nothing else moves', (tester) async {
      final world = _World()
        ..capabilities(previews: _bothPreviews)
        ..publisher = _RefusingPreview.new;
      await _open(tester, world);
      await tester.tap(find.text('Cat'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // The default was refused: said once, and the form is there without it.
      expect(find.text('The previous step is still running. One moment.'), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);
      expect(_publish(tester).source?.preview, isNull);
      await _clearNotice(tester);
      await _settle(tester);
      expect(find.text('The previous step is still running. One moment.'), findsNothing);
      // Still offered, because the workshop takes it.
      expect(tester.widget<Switch>(_previewSwitch).value, isFalse);

      await tester.enterText(_field('author'), 'Someone');
      await tester.ensureVisible(_previewSwitch);
      await tester.tap(_previewSwitch);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('The previous step is still running. One moment.'), findsOneWidget);
      expect(tester.widget<Switch>(_previewSwitch).value, isFalse);
      expect(tester.widget<TextField>(_field('author')).controller!.text, 'Someone');
      _expectWords(tester);
      await _clearNotice(tester);
    });

    testWidgets('a pet too large for a preview: the reason and the way on, in words', (tester) async {
      final world = _World()..capabilities(previews: _bothPreviews);
      world.drafts.beforeReturn = (_) async {
        if (world.drafts.preparations == 1) throw const WorkshopException('workshop_preview_dimensions');
      };
      await _open(tester, world);
      await _fillForm(tester);
      await tester.tap(find.text('Next'));
      await _settle(tester);

      expect(find.text('This pet\'s frame is larger than 512 px, so it can\'t have a preview. Turn the preview off to submit as usual.'), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);
      _expectWords(tester);

      await _tapVisible(tester, _previewSwitch);
      expect(find.textContaining('can\'t have a preview'), findsNothing);
      await tester.tap(find.text('Next'));
      await _settle(tester);
      expect(find.text('No preview'), findsOneWidget);
    });

    testWidgets('a workshop that stopped taking previews: said in words, and the preview stays removable', (
      tester,
    ) async {
      final world = _World()..capabilities(previews: _bothPreviews);
      world.client.creating = (_) async =>
          throw const WorkshopException('workshop_preview_unsupported', mutationNotSent: true);
      await _open(tester, world);
      await _toReview(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Submit'));
      await _settle(tester);

      expect(find.text('This Workshop isn\'t taking previews right now. Submit without one as usual.'), findsOneWidget);
      _expectWords(tester);

      // The workshop's answer, read again, no longer lists any picture.
      world.capabilities();
      await _container(tester).read(workshopAccessProvider.notifier).refresh();
      await _settle(tester);
      await _tapVisible(tester, find.text('Go back and edit'));
      expect(tester.widget<Switch>(_previewSwitch).value, isTrue, reason: 'what is set can still be taken off');

      await _tapVisible(tester, _previewSwitch);
      expect(_previewSwitch, findsNothing, reason: 'and is not offered again');
      world.client.creating = null;
      await tester.tap(find.text('Next'));
      await _settle(tester);
      await _tapVisible(tester, find.byKey(const ValueKey('workshop-publish-rights')));
      await tester.tap(find.widgetWithText(FilledButton, 'Submit'));
      await _settle(tester);
      expect(world.client.creates.last.metadata.previewSource, isNull);
      expect(find.text('Sent to the Workshop, waiting for review'), findsOneWidget);
    });

    test('every preview failure has its own sentence', () {
      final l10n = lookupL10n(AppLocale.en);
      final sentences = {
        for (final code in [
          'workshop_preview_dimensions',
          'workshop_preview_conflict',
          'workshop_preview_missing',
          'workshop_preview_unsupported',
          'workshop_preview_size',
          'workshop_preview_png',
        ])
          code: workshopPublishErrorText(l10n, WorkshopException(code)),
      };
      expect(sentences.values.toSet(), hasLength(sentences.length));
      for (final sentence in sentences.values) {
        expect(sentence, isNot(l10n.workshopErrorGeneric));
        expect(sentence, isNot(contains('workshop_')));
      }
      expect(sentences['workshop_preview_conflict'], contains('Remove the cover'));
      expect(sentences['workshop_preview_dimensions'], contains('Turn the preview off'));
    });

    for (final kind in ['pet', 'theme']) {
      testWidgets('the $kind group fits 360dp at 1.3×', (tester) async {
        var pick = 0;
        final world = _World()
          ..capabilities(previews: _bothPreviews)
          ..sources = [publishSource, _theme]
          ..pickCover = () async {
            if (pick++ == 0) return workshopPng(512, 256);
            throw const WorkshopException('workshop_preview_dimensions');
          };
        await _open(tester, world, size: const Size(360, 740), textScale: 1.3);
        if (kind == 'pet') {
          await _tapVisible(tester, find.text('Cat'));
          expect(_previewSwitch, findsOneWidget);
          await _tapVisible(tester, _previewSwitch);
        } else {
          await _tapVisible(tester, find.text('Buddy'));
          expect(find.text('Choose a cover'), findsOneWidget);
          final pick = find.byKey(const ValueKey('workshop-publish-cover-pick'));
          await tester.ensureVisible(pick);
          await tester.pump();
          tester.widget<ListPageRow>(pick).onTap!();
          await tester.runAsync(() async {
            for (var i = 0; i < 20; i++) {
              await tester.pump(const Duration(milliseconds: 20));
              await Future<void>.delayed(const Duration(milliseconds: 20));
            }
          });
          await _settle(tester);
          expect(find.byType(WorkshopCoverThumb), findsOneWidget);
          // The cover with a refusal under it is the tallest this group gets.
          await _tapCover(tester, find.text('Replace'));
          expect(find.text('This image has too many pixels. Shrink it and choose again.'), findsOneWidget);
          await _tapVisible(tester, find.text('Remove'));
          await _tapCover(tester, find.text('Choose a cover'));
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('letting go of the local record', () {
    testWidgets('not offered where the state layer does not allow it', (tester) async {
      final world = _World(recovery: WorkshopPendingAbandonRange.currentAccount);
      await _open(tester, world);
      expect(_letGo, findsNothing, reason: 'sources');
      await _fillForm(tester);
      expect(_letGo, findsNothing, reason: 'form');
      await tester.tap(find.text('Next'));
      await _settle(tester);
      expect(_letGo, findsNothing, reason: 'packed result');
      await _tapVisible(tester, find.byKey(const ValueKey('workshop-publish-rights')));
      await tester.tap(find.widgetWithText(FilledButton, 'Submit'));
      await _settle(tester);

      // A result whose record was cleared has nothing left to let go.
      expect(find.text('Sent to the Workshop, waiting for review'), findsOneWidget);
      expect(_publish(tester).canRequestPendingAbandonment, isFalse);
      expect(_letGo, findsNothing);
    });

    testWidgets('a check that failed for another reason offers only 「重试」', (tester) async {
      final world = _World(recovery: WorkshopPendingAbandonRange.currentAccount);
      world.preferences.reading = (_) async => throw const WorkshopException('workshop_storage');
      await _open(tester, world);

      expect(find.text('Couldn\'t read the record of your last submission'), findsOneWidget);
      expect(_publish(tester).canRequestPendingAbandonment, isFalse);
      expect(find.text('Retry'), findsOneWidget);
      expect(_letGo, findsNothing);
    });

    testWidgets('offered on the failed check, quietly under 「重试」', (tester) async {
      final world = _World(recovery: WorkshopPendingAbandonRange.allLocalAccounts);
      world.preferences.reading = (_) async => throw const WorkshopException('workshop_preferences');
      await _open(tester, world);

      expect(find.text('Couldn\'t read the record of your last submission'), findsOneWidget);
      expect(_publish(tester).canRequestPendingAbandonment, isTrue);
      expect(_letGo, findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Let go of this record'), findsNothing);
      expect(find.widgetWithText(OutlinedButton, 'Retry'), findsOneWidget, reason: 'retrying stays the button');
      expect(tester.getTopLeft(_letGo).dy, greaterThan(tester.getBottomLeft(find.text('Retry')).dy));
      expect(world.journal.abandoned, isEmpty);
      _expectWords(tester);
    });

    testWidgets('offered on an unfinished submission, beside the primary button', (tester) async {
      final world = _World(recovery: WorkshopPendingAbandonRange.currentAccount);
      await _open(tester, world);
      await _toUnknown(tester, world);

      expect(find.text('Not sure whether it was sent'), findsOneWidget);
      expect(_letGo, findsOneWidget);
      expect(find.byType(FilledButton), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Check result'), findsOneWidget);
    });

    testWidgets('offered on a result whose record could not be cleared', (tester) async {
      final world = _World(recovery: WorkshopPendingAbandonRange.currentAccount);
      world.preferences.clearing = (_, _) async => throw StateError('disk');
      await _open(tester, world);
      await _toReview(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Submit'));
      await _settle(tester);

      expect(find.text('Sent to the Workshop, waiting for review'), findsOneWidget);
      expect(find.text('The result is confirmed, but the record on this phone couldn\'t be cleared.'), findsOneWidget);
      expect(_letGo, findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Let go of this record'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('this account only: the dialog names both addresses, and 「取消」 changes nothing', (tester) async {
      final world = _World(recovery: WorkshopPendingAbandonRange.currentAccount);
      await _open(tester, world);
      await _toUnknown(tester, world);
      final creates = world.client.creates.length;

      await _tapVisible(tester, _letGo);
      expect(_letGoDialog, findsOneWidget);
      Finder said(String part) => find.descendant(of: _letGoDialog, matching: find.textContaining(part));
      expect(find.text('Let go of this phone\'s record?'), findsOneWidget);
      expect(said('this GitHub account'), findsOneWidget);
      expect(said(authWorker.host), findsOneWidget);
      expect(said('only this phone'), findsOneWidget);
      expect(said('all accounts'), findsNothing);
      expect(said('isn’t notified to cancel'), findsOneWidget);
      expect(said('My uploads'), findsOneWidget);
      expect(said('duplicate'), findsOneWidget);
      expect(find.descendant(of: _letGoDialog, matching: find.widgetWithText(TextButton, 'Cancel')), findsOneWidget);
      expect(find.descendant(of: _letGoDialog, matching: find.widgetWithText(FilledButton, 'Let go')), findsOneWidget);
      _expectWords(tester);

      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await _settle(tester);
      expect(_letGoDialog, findsNothing);
      expect(world.journal.abandoned, isEmpty);
      expect(world.preferences.pending, hasLength(1));
      expect(_publish(tester).hasPending, isTrue);
      expect(world.client.creates, hasLength(creates));
      expect(find.text('Not sure whether it was sent'), findsOneWidget);
      expect(find.text('This phone\'s record was let go'), findsNothing);
      // Asking again is a new offer, and a new question.
      await _tapVisible(tester, _letGo);
      expect(_letGoDialog, findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await _settle(tester);
    });

    testWidgets('every account: the dialog says the whole phone\'s records go', (tester) async {
      final world = _World(recovery: WorkshopPendingAbandonRange.allLocalAccounts);
      world.preferences.reading = (_) async => throw const WorkshopException('workshop_preferences');
      await _open(tester, world);

      await _tapVisible(tester, _letGo);
      Finder said(String part) => find.descendant(of: _letGoDialog, matching: find.textContaining(part));
      expect(said('Local submission records can’t be read'), findsOneWidget);
      expect(said('all accounts'), findsOneWidget);
      expect(said('only this phone'), findsNothing);
      expect(said('this GitHub account'), findsOneWidget);
      expect(said(authWorker.host), findsOneWidget);
      expect(said('isn’t notified to cancel'), findsOneWidget);
      expect(said('duplicate'), findsOneWidget);
      _expectWords(tester);

      await tester.tap(find.widgetWithText(FilledButton, 'Let go'));
      await _settle(tester);
      expect(world.journal.abandoned.single.range, WorkshopPendingAbandonRange.allLocalAccounts);
      expect(find.text('This phone\'s record was let go'), findsOneWidget);
      // The check is done with: a new submission can start.
      expect(find.text('Choose what to submit'), findsOneWidget);
      expect(find.text('Couldn\'t read the record of your last submission'), findsNothing);
      _expectNoCancelClaim(tester);
      await _clearNotice(tester);
    });

    testWidgets('result unknown: the same offer goes back, and the form returns with the tick taken back', (
      tester,
    ) async {
      late _RecordingPublisher publisher;
      final world = _World(recovery: WorkshopPendingAbandonRange.currentAccount)
        ..publisher = () => publisher = _RecordingPublisher();
      await _open(tester, world);
      await _toUnknown(tester, world);
      final creates = world.client.creates.length;

      await _tapVisible(tester, _letGo);
      final offer = _publish(tester).abandonOffer;
      expect(offer, isNotNull);
      expect(publisher.confirmed, isEmpty, reason: 'nothing is removed before the person agrees');
      await tester.tap(find.widgetWithText(FilledButton, 'Let go'));
      await _settle(tester);

      expect(publisher.confirmed.single, same(offer));
      expect(world.journal.abandoned, hasLength(1));
      expect(world.preferences.pending, isEmpty);
      expect(world.client.creates, hasLength(creates), reason: 'nothing is sent to the workshop');
      expect(find.text('This phone\'s record was let go'), findsOneWidget);
      _expectNoCancelClaim(tester);
      _expectWords(tester);
      // Editable again, with what was typed and without the rights tick.
      expect(find.text('Next'), findsOneWidget);
      expect(tester.widget<TextField>(_field('id')).controller!.text, 'cat');
      expect(tester.widget<TextField>(_field('title-zh')).controller!.text, '小猫');
      expect(_publish(tester).hasPending, isFalse);
      expect(_publish(tester).input.rightsConfirmed, isFalse);
      expect(_letGo, findsNothing);
      await _clearNotice(tester);
    });

    testWidgets('result known: the result stays, and only the blocked record is repaired', (tester) async {
      late _RecordingPublisher publisher;
      final world = _World(recovery: WorkshopPendingAbandonRange.currentAccount)
        ..publisher = () => publisher = _RecordingPublisher();
      world.preferences.clearing = (_, _) async => throw StateError('disk');
      await _open(tester, world);
      await _toReview(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Submit'));
      await _settle(tester);
      final result = _publish(tester).result;
      final creates = world.client.creates.length;

      await _tapVisible(tester, _letGo);
      Finder said(String part) => find.descendant(of: _letGoDialog, matching: find.textContaining(part));
      expect(said('isn’t notified to cancel'), findsOneWidget);
      expect(said('result stays unchanged'), findsOneWidget);
      expect(said('resubmit'), findsNothing, reason: 'the workshop has it: nothing needs sending again');
      final offer = _publish(tester).abandonOffer;
      await tester.tap(find.widgetWithText(FilledButton, 'Let go'));
      await _settle(tester);

      expect(publisher.confirmed.single, same(offer));
      expect(_publish(tester).result, same(result));
      expect(_publish(tester).hasPending, isFalse);
      expect(world.client.creates, hasLength(creates));
      expect(find.text('Sent to the Workshop, waiting for review'), findsOneWidget);
      expect(find.text('The result is confirmed, but the record on this phone couldn\'t be cleared.'), findsNothing);
      expect(find.text('This phone\'s record was let go'), findsOneWidget);
      expect(_letGo, findsNothing);
      _expectNoCancelClaim(tester);
      await _clearNotice(tester);
    });

    testWidgets('a record left from an earlier visit: let go, then its details go to the next form', (tester) async {
      final world = _World(recovery: WorkshopPendingAbandonRange.currentAccount);
      world.client.creating = (_) async => throw const WorkshopException('workshop_network');
      await _open(tester, world);
      await _toReview(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Submit'));
      await _settle(tester);
      await tester.pumpWidget(const SizedBox.shrink());
      await _open(tester, world);
      expect(find.text('One submission isn\'t finished'), findsOneWidget);
      final creates = world.client.creates.length;

      await _tapVisible(tester, _letGo);
      await tester.tap(find.widgetWithText(FilledButton, 'Let go'));
      await _settle(tester);
      await _clearNotice(tester);

      expect(world.client.creates, hasLength(creates));
      expect(find.text('Choose what to submit'), findsOneWidget);
      await _tapVisible(tester, find.text('Cat'));
      expect(tester.widget<TextField>(_field('title-zh')).controller!.text, '小猫');
      expect(tester.widget<TextField>(_field('source')).controller!.text, 'https://source.example/cat');
    });

    testWidgets('a confirmation that went stale is said in words, and can be asked again', (tester) async {
      final world = _World(recovery: WorkshopPendingAbandonRange.currentAccount);
      await _open(tester, world);
      await _toUnknown(tester, world);
      world.journal.abandoning = () async => throw const WorkshopException('workshop_confirmation_stale');

      await _tapVisible(tester, _letGo);
      await tester.tap(find.widgetWithText(FilledButton, 'Let go'));
      await _settle(tester);

      expect(find.text('The record just changed. Tap again to confirm it anew.'), findsOneWidget);
      expect(find.text('This phone\'s record was let go'), findsNothing);
      expect(find.text('Not sure whether it was sent'), findsOneWidget);
      expect(_publish(tester).hasPending, isTrue);
      expect(world.journal.abandoned, isEmpty);
      _expectWords(tester);

      world.journal.abandoning = null;
      await _tapVisible(tester, _letGo);
      expect(_letGoDialog, findsOneWidget);
      expect(find.text('The record just changed. Tap again to confirm it anew.'), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'Let go'));
      await _settle(tester);
      expect(world.journal.abandoned, hasLength(1));
      expect(find.text('This phone\'s record was let go'), findsOneWidget);
      await _clearNotice(tester);
    });

    testWidgets('a record that could not be removed, or cannot be here, is said in words', (tester) async {
      final world = _World(recovery: WorkshopPendingAbandonRange.currentAccount);
      await _open(tester, world);
      await _toUnknown(tester, world);
      world.journal.abandoning = () async => throw StateError('disk');
      await _tapVisible(tester, _letGo);
      await tester.tap(find.widgetWithText(FilledButton, 'Let go'));
      await _settle(tester);

      expect(find.text('Couldn\'t save the record on this phone, so this step didn\'t continue.'), findsOneWidget);
      expect(find.text('This phone\'s record was let go'), findsNothing);
      expect(_publish(tester).hasPending, isTrue);
      _expectWords(tester);

      // Preferences without the recovery seam: asked for, and refused.
      await tester.pumpWidget(const SizedBox.shrink());
      final plain = _World();
      plain.preferences.reading = (_) async => throw const WorkshopException('workshop_preferences');
      await _open(tester, plain);
      await _tapVisible(tester, _letGo);
      expect(_letGoDialog, findsNothing);
      expect(find.text('This version can\'t let go of the record here.'), findsOneWidget);
      expect(find.text('Couldn\'t read the record of your last submission'), findsOneWidget);
      _expectWords(tester);
    });

    for (final (name, range, prepare)
        in <(String, WorkshopPendingAbandonRange, Future<void> Function(WidgetTester, _World))>[
      ('the failed check', WorkshopPendingAbandonRange.allLocalAccounts, (tester, world) async {}),
      ('an unknown result', WorkshopPendingAbandonRange.currentAccount, (tester, world) => _toUnknown(tester, world)),
      ('a result with its record kept', WorkshopPendingAbandonRange.currentAccount, (tester, world) async {
        world.preferences.clearing = (_, _) async => throw StateError('disk');
        await _toReview(tester);
        await tester.tap(find.widgetWithText(FilledButton, 'Submit'));
        await _settle(tester);
      }),
    ]) {
      testWidgets('$name with its dialog and its refusal fits 360dp at 1.3×', (tester) async {
        final world = _World(recovery: range);
        if (name == 'the failed check') {
          world.preferences.reading = (_) async => throw const WorkshopException('workshop_preferences');
        }
        await _open(tester, world, size: const Size(360, 740), textScale: 1.3);
        await prepare(tester, world);
        world.journal.abandoning = () async => throw const WorkshopException('workshop_confirmation_stale');

        await _tapVisible(tester, _letGo);
        expect(_letGoDialog, findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.widgetWithText(FilledButton, 'Let go'));
        await _settle(tester);
        expect(find.text('The record just changed. Tap again to confirm it anew.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('narrow screen, large type', () {
    for (final (name, prepare) in <(String, Future<void> Function(WidgetTester, _World))>[
      ('disclosure', (tester, world) async {}),
      ('form with every error', (tester, world) async {
        await _tapVisible(tester, find.text('Cat'));
        await tester.enterText(_field('title-zh'), '');
        await tester.tap(find.text('Next'));
        await _settle(tester);
      }),
      ('packed result', (tester, world) async {
        await _fillForm(tester);
        await tester.tap(find.text('Next'));
        await _settle(tester);
      }),
      ('unknown result', (tester, world) async {
        world.client.creating = (_) async => throw const WorkshopException('workshop_timeout', resultUnknown: true);
        await _toReview(tester);
        await tester.tap(find.widgetWithText(FilledButton, 'Submit'));
        await _settle(tester);
      }),
    ]) {
      testWidgets('$name fits 360dp at 1.3×', (tester) async {
        final world = _World();
        if (name == 'disclosure') world.preferences.accepted.clear();
        await _open(tester, world, size: const Size(360, 740), textScale: 1.3);
        await prepare(tester, world);
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('theme source prefills description, tags, bilingual title, category, and allows recommended tag chips', (tester) async {
    final pack = ThemePack.parse({
      'schema': 1,
      'id': 'cobalt-codex',
      'name': 'Cobalt Codex',
      'title': {'zh': '钴蓝手稿', 'en': 'Cobalt Codex'},
      'description': '纸墨风长文阅读主题',
      'tags': ['纸墨'],
      'author': 'Studio',
      'license': 'MIT',
      'source': 'https://example.com/cobalt',
      'surfaces': {'preset': 'paper'},
      'typography': {'readingFont': 'serif'},
    });
    final world = _World()
      ..capabilities()
      ..sources = [WorkshopPublishSource.fromThemePack(pack)];
    await _open(tester, world);
    final container = ProviderScope.containerOf(tester.element(find.byType(WorkshopPublishPage)));

    await _tapVisible(tester, find.text('Cobalt Codex'));
    expect((tester.widget<TextField>(_field('title-zh'))).controller?.text, '钴蓝手稿');
    expect((tester.widget<TextField>(_field('title-en'))).controller?.text, 'Cobalt Codex');
    expect((tester.widget<TextField>(_field('description'))).controller?.text, '纸墨风长文阅读主题');
    expect((tester.widget<TextField>(_field('tags'))).controller?.text, '纸墨');

    // Toggle a recommended tag chip ("衬线") and switch category chip ("玻璃").
    await _tapVisible(tester, find.widgetWithText(ChoiceChip, 'Glass'));
    await _tapVisible(tester, find.widgetWithText(ChoiceChip, '衬线'));
    expect((tester.widget<TextField>(_field('tags'))).controller?.text, '纸墨, 衬线');

    await tester.tap(find.text('Next'));
    await _settle(tester);
    final meta = container.read(workshopPublishProvider).preparedMetadata!;
    expect(meta.category, 'glass');
    expect(meta.description, '纸墨风长文阅读主题');
    expect(meta.tags, ['纸墨', '衬线']);
  });
}

/// A publisher that is busy with something else: picks are not accepted.
class _RefusingPublisher extends WorkshopPublishController {
  @override
  bool selectSource(WorkshopPublishSource source) {
    state = state.copyWith(error: const WorkshopException('workshop_busy'));
    return false;
  }
}

/// A publisher that takes the source but not a change of its picture.
class _RefusingPreview extends WorkshopPublishController {
  @override
  bool setPreview(WorkshopPreviewInput? preview) {
    state = state.copyWith(error: const WorkshopException('workshop_busy'));
    return false;
  }
}

/// The real publisher, noting which offer each confirmation was given.
class _RecordingPublisher extends WorkshopPublishController {
  final confirmed = <WorkshopPendingAbandonOffer>[];

  @override
  Future<void> confirmPendingAbandonment(WorkshopPendingAbandonOffer offered) {
    confirmed.add(offered);
    return super.confirmPendingAbandonment(offered);
  }
}

/// A publisher that takes the form but not a change of the rights tick.
class _RefusingTick extends WorkshopPublishController {
  @override
  bool setInput(WorkshopPublicationInput input) {
    if (input.rightsConfirmed) {
      state = state.copyWith(error: const WorkshopException('workshop_busy'));
      return false;
    }
    return super.setInput(input);
  }
}
