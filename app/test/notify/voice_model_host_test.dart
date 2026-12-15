// The voice model's failure notice (lib/ui/notify/voice_model_host.dart): its
// Retry is a download the person asked for, so it asks about mobile data the
// same way the settings card does.

import 'dart:async';

import 'package:dsh_app/state/voice_model_state.dart';
import 'package:dsh_app/ui/notify/voice_model_host.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../chat/support/harness.dart';

/// A failed model whose events the test sends; the network kind can change.
class _FailedModel extends VoiceModelController {
  final sent = StreamController<VoiceModelEvent>.broadcast();
  bool isMetered = false;
  final actions = <String>[];

  @override
  VoiceModelState build() =>
      const VoiceModelState(status: VoiceModelStatus.failed, doneBytes: 41000000, failure: VoiceModelFailure.network);
  @override
  Stream<VoiceModelEvent> get events => sent.stream;
  @override
  Future<void> refresh() async {}
  @override
  void setForeground(bool foreground) {}
  @override
  Future<bool> metered() async => isMetered;
  @override
  Future<void> download() async => actions.add('download');
  @override
  Future<void> redownload() async => actions.add('redownload');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Retry on the failure notice asks about mobile data first, like the settings card', (tester) async {
    final model = _FailedModel();
    await tester.pumpWidget(
      testApp(const Scaffold(body: VoiceModelHost()), overrides: [voiceModelProvider.overrideWith(() => model)]),
    );
    await tester.pump();

    Future<void> fail() async {
      model.sent.add(const VoiceModelEvent(VoiceModelEventKind.failed, failure: VoiceModelFailure.network));
      await tester.pumpAndSettle();
      expect(find.text('Voice model download failed: Couldn’t reach the download source'), findsOneWidget);
    }

    // Started on Wi-Fi and failed; by the time Retry is tapped the phone is on mobile data.
    await fail();
    model.isMetered = true;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Download over mobile data?'), findsOneWidget);
    expect(find.text('The voice model is about 200 MB and will use mobile data.'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(model.actions, isEmpty, reason: 'declined: nothing downloads');

    await fail();
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('voice-model-metered-ok')));
    await tester.pumpAndSettle();
    expect(model.actions, ['download'], reason: 'confirmed: one download');
  });

  testWidgets('on Wi-Fi Retry on the failure notice starts at once', (tester) async {
    final model = _FailedModel();
    await tester.pumpWidget(
      testApp(const Scaffold(body: VoiceModelHost()), overrides: [voiceModelProvider.overrideWith(() => model)]),
    );
    await tester.pump();
    model.sent.add(const VoiceModelEvent(VoiceModelEventKind.failed, failure: VoiceModelFailure.network));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(model.actions, ['download']);
  });

  testWidgets('Retry after a failed Redownload asks for the whole model again', (tester) async {
    final model = _FailedModel();
    await tester.pumpWidget(
      testApp(const Scaffold(body: VoiceModelHost()), overrides: [voiceModelProvider.overrideWith(() => model)]),
    );
    await tester.pump();
    model.sent.add(const VoiceModelEvent(VoiceModelEventKind.failed, failure: VoiceModelFailure.network, again: true));
    await tester.pumpAndSettle();
    expect(find.text('Voice model download failed: Couldn’t reach the download source'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(model.actions, ['redownload']);
  });
}
