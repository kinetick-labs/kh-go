/// Test-only, immutable page snapshots produced by the real state controllers.
///
/// These factories use the repository's existing in-memory test seams. They do
/// not open HTTP, archives, platform channels, or private files, and instantiate
/// no widgets. Await a factory, then render its public state in a preview or a
/// golden test. Its container has already been disposed: disclosure/replacement/
/// report tokens describe that snapshot and are NOT authorization for a new live
/// controller. Interactive previews must drive their own live notifier instead.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dsh_app/state/workshop_account_state.dart';
import 'package:dsh_app/state/workshop_auth_state.dart';
import 'package:dsh_app/state/workshop_catalog_state.dart';
import 'package:dsh_app/state/workshop_dependencies.dart';
import 'package:dsh_app/state/workshop_install_state.dart';
import 'package:dsh_app/state/workshop_installed_state.dart';
import 'package:dsh_app/state/workshop_preferences.dart';
import 'package:dsh_app/state/workshop_publication.dart';
import 'package:dsh_app/state/workshop_publish_sources.dart';
import 'package:dsh_app/state/workshop_publish_state.dart';
import 'package:dsh_app/state/workshop_report_state.dart';
import 'package:dsh_app/state/workshop_submissions_state.dart';
import 'package:dsh_app/workshop/workshop_client.dart';
import 'package:dsh_app/workshop/workshop_models.dart';
import 'package:dsh_app/workshop/workshop_preview.dart';
import 'package:dsh_app/workshop/workshop_receipt.dart';
import 'package:dsh_app/workshop/workshop_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/workshop_auth_test_support.dart';
import '../state/workshop_personal_test_support.dart';
import '../state/workshop_publish_test_support.dart';
import '../state/workshop_state_support.dart';
import '../workshop/support.dart' show workshopCaps;

part 'workshop_preview_samples.dart';
part 'workshop_browse_samples.dart';
part 'workshop_install_samples.dart';
part 'workshop_installed_samples.dart';
part 'workshop_access_samples.dart';
part 'workshop_publish_samples.dart';
part 'workshop_personal_samples.dart';
part 'workshop_recovery_samples.dart';

/// All names and attribution are synthetic layout data, not real publications.
/// Long names are still legal metadata (at most 120 Unicode code points).
/// Invalid over-limit text is provided separately by the form-error factories.
enum WorkshopSampleText { shortChinese, longChinese, emoji, english }

WorkshopPublicationInput workshopSampleInput({
  WorkshopSampleText text = WorkshopSampleText.shortChinese,
  bool rights = false,
}) {
  final (title, english, author, description, tags) = switch (text) {
    WorkshopSampleText.shortChinese => (
      'Moon White', 'Moon Cat', 'Ahe', 'Quietly accompany you to complete today’s little tasks.', ['Pixel', 'Companionship']),
    WorkshopSampleText.longChinese => (
      'A night-watch cat living by the window of an old bookstore—accompanies you to finish the last page, write down today’s thoughts, guard a warm lamp on rainy days, and count the stars on the eaves on clear nights;'
      'For you who love the smell of paper, quiet music, and long walks, and for everyone who is seriously completing small wishes and living each day gently and firmly',
      'The Little Night Watcher at the Bookshop Window',
      'The hand-drawn creation group of the Mountain Post Office and the Old Bookstore',
      'This night-watch cat comes from an old bookstore we often visit. It always rests its tail on the windowsill, listens to raindrops falling on the awning at the door, and gently looks up when the owner tidies the bookshelves.'
      'We drew these quiet little movements into this character, hoping it can accompany you while reading, writing, or just leaving a little time that is not rushed.'
      'The artwork uses soft warm gray and light gold, suitable for bright or dark backgrounds; every frame keeps the slight undulations of pencil lines, making the character look as if it walked out of a journal.'
      'This version adds details of blinking and ear twitching, and adjusts the rhythm of the tail swing. The name, image, and animation were all organized together by the creation group,'
      'You are welcome to share your desktop setup after crediting the author, and also welcome to tell us which moment you like best.'
      'If it reminds you of a familiar night, a book you are halfway through, or a friend who always patiently listens to you, then that is the encounter we look forward to most.'
      'May you leave a little space every day for the things you like.',
      ['Hand-drawn character', 'Reading', 'Night']),
    WorkshopSampleText.emoji => (
      'Cloud Traveler ☁️✨', 'Cloud Traveller ☁️✨', 'Acheng 🎨',
      'Set off with a little lamp; when you meet stars, stop and take a look 🌙', ['Journey', 'Starry sky ✨']),
    WorkshopSampleText.english => (
      'Evening Fox', 'Evening Fox', 'Maple Studio',
      'A quiet companion for reading, coding, and late evening sketches.',
      ['evening', 'hand-drawn']),
  };
  return WorkshopPublicationInput(id: 'moon-cat', version: '2.0.0', minApp: '1.0.0',
    titleZh: title, titleEn: english, author: author, license: 'CC-BY-4.0',
    source: 'https://samples.example/characters/moon-cat', description: description,
    tags: tags, rightsConfirmed: rights);
}

WorkshopEntry workshopSampleEntry({String kind = 'pet', String id = 'moon-cat',
  String version = '2.0.0', String minApp = '1.0.0',
  WorkshopSampleText text = WorkshopSampleText.shortChinese,
  List<String> blocked = const [], String? hash}) {
  final input = workshopSampleInput(text: text).copyWith(id: id, version: version, minApp: minApp);
  final metadata = {...input.declaration(kind), 'sha256': hash ?? 'a' * 64, 'size': 4};
  return WorkshopEntry.fromJson({...metadata,
    'url': '/market/workshop/$kind/$id/$version/${metadata['sha256']}.zip',
    'blockedVersions': blocked});
}

WorkshopInstalled workshopSampleInstalled({String kind = 'pet', String id = 'moon-cat',
  String version = '2.0.0', Uri? origin, String? issue, String? hash}) => WorkshopInstalled(
    localId: kind == 'companion' ? 'companion' : 'user-$id', issue: issue,
    receipt: WorkshopReceipt(kind: kind, id: id, version: version,
      sha256: hash ?? 'a' * 64, origin: origin ?? stateOrigin));

WorkshopCatalogSnapshot _sampleCatalog({List<WorkshopEntry>? entries,
  bool stale = false, bool companion = true,
  List<WorkshopInstalled> withdrawn = const [], WorkshopException? refreshError,
  String? cacheIssue}) => WorkshopCatalogSnapshot(
    catalog: WorkshopCatalog.fromJson({
      'schema': 1, 'generatedAt': '2026-11-12T00:00:00.000Z',
      'features': {'uploads': true, 'companion': companion},
      'entries': (entries ?? [workshopSampleEntry()]).map((item) => item.toJson()).toList(),
      'withdrawn': [for (final item in withdrawn) {
        'kind': item.receipt.kind, 'id': item.receipt.id, 'version': item.receipt.version,
        'reason': 'The author withdrew this version and is preparing to add licensing information.', 'at': '2026-11-12T00:00:00.000Z',
      }],
    }), fetchedAt: DateTime.utc(2026, 11, 12), stale: stale,
    refreshError: refreshError, cacheIssue: cacheIssue);

/// A controlled gate. No wall-clock delay or fake timer decides when a
/// sample is captured. Every caller releases and drains its started operation.
class _SampleGate {
  final entered = Completer<void>();
  final _release = Completer<void>();
  Future<void> wait() {
    if (!entered.isCompleted) entered.complete();
    return _release.future;
  }
  void release() {
    if (!_release.isCompleted) _release.complete();
  }
}

Future<T> _sampleWhile<T, R>(Future<R> pending, _SampleGate gate, T Function() read) async {
  final settled = stateSettled(pending);
  try {
    await Future.any<void>([
      gate.entered.future,
      pending.then<void>((_) {
        if (!gate.entered.isCompleted) {
          throw StateError('Sample operation completed before its capture gate');
        }
      }),
    ]);
    return read();
  } finally {
    gate.release();
    await settled;
  }
}

class _LocalSample {
  _LocalSample({StatePackages? packages, StateClient? client, String appVersion = '2.0.0',
    bool configured = true, WorkshopPackageChanged? changed})
    : packages = packages ?? StatePackages(), client = client ?? StateClient() {
    repository = StateRepository(this.client, this.packages, appVersion: appVersion);
    container = stateContainer(packages: this.packages,
      sources: [StateSource(this.client, repository)], configured: configured, changed: changed);
  }
  final StatePackages packages;
  final StateClient client;
  late final StateRepository repository;
  late final ProviderContainer container;
  Future<void> catalogReady() => container.read(workshopCatalogProvider.notifier).ready;
  Future<void> installedReady() async {
    await container.read(workshopInstalledProvider.notifier).ready;
    await catalogReady();
    await container.read(workshopInstalledProvider.notifier).refresh();
  }
  void dispose() => container.dispose();
}
