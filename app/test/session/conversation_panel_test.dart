// A phone's header and side panel: the title gets the header's width, the model moves
// beside the composer, and the panel shows the conversation's panes.

import 'package:dsh_app/plugins/native/native_model.dart';
import 'package:dsh_app/plugins/native/native_state.dart';
import 'package:dsh_app/state/agents_state.dart';
import 'package:dsh_app/state/chat_state.dart';
import 'package:dsh_app/state/features_state.dart' show jobsProvider;
import 'package:dsh_app/state/quick_panel_state.dart';
import 'package:dsh_app/state/session_detail_state.dart';
import 'package:dsh_app/ui/chat/chat_header.dart';
import 'package:dsh_app/ui/chat/chat_screen.dart';
import 'package:dsh_app/ui/chat/composer.dart';
import 'package:dsh_app/ui/chat/empty_state.dart' show chatClock;
import 'package:dsh_app/ui/chat/mention/mention_text_controller.dart';
import 'package:dsh_app/ui/chat/model_sheet.dart';
import 'package:dsh_app/ui/chat/voice/voice_bridge.dart';
import 'package:dsh_app/ui/chat/voice/voice_controller.dart';
import 'package:dsh_app/ui/chat/widgets/attachments.dart' show AttachButton;
import 'package:dsh_app/ui/session/conversation_overview.dart';
import 'package:dsh_app/ui/session/conversation_panel.dart';
import 'package:dsh_app/ui/session/conversation_panes.dart';
import 'package:dsh_app/ui/session/session_detail_page.dart' show ChangesTab, JobsTab;
import 'package:dsh_app/ui/session/session_tab.dart';
import 'package:dsh_app/ui/shell/drawer/drawer_destination.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../chat/support/composer_fakes.dart';
import '../chat/support/harness.dart';
import '../chat/support/sample_chat.dart';

ChatState _chat() => ChatState(
  items: <ChatItem>[
    user(1, 'Question'),
    assistant(2, 'Answer', rowKey: 'm'),
  ],
  title: 'Fix the duplicate login submission issue and add regression tests',
  loading: false,
);

/// Fixed goal, plan and to-dos instead of the Host's projections.
class _Panels extends SessionPanelsController {
  _Panels(super.sessionId, this.panels);
  final SessionPanels panels;

  @override
  SessionPanels build() => panels;
}

ChatHarness _harness({
  Map<String, ChatState>? states,
  List<Override> extra = const [],
  SessionPanels panels = SessionPanels.empty,
}) => ChatHarness(
  session: 's1',
  states: states ?? {'s1': _chat()},
  extra: [sessionPanelsProvider.overrideWith2((id) => _Panels(id, panels)), ...extra],
);

const _jobs = [
  JobInfo(id: 'j1', kind: 'bash', label: 'npm run dev', status: 'running'),
  JobInfo(id: 'j2', kind: 'bash', label: 'flutter test', status: 'completed'),
];

void main() {
  setUpAll(() async {
    await loadTestFonts();
    chatClock = () => DateTime(2026, 10, 23, 9);
  });

  group('the header', () {
    Future<void> screen(WidgetTester tester, Size size) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      mockClipboard(tester);
      await tester.pumpWidget(testApp(const ChatScreen(), overrides: _harness().overrides));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    testWidgets('on a phone the title has the room, the model under it', (tester) async {
      await screen(tester, const Size(390, 844));
      expect(find.byType(ModelChip), findsNothing);
      expect(find.descendant(of: find.byType(ChatHeader), matching: find.textContaining('V4 Pro')), findsNothing);
      final title = tester.getRect(find.byKey(const ValueKey('chat-title-pill')));
      final call = tester.getRect(find.byKey(const ValueKey('chat-call')));
      expect(call.left - title.right, lessThan(12), reason: 'a long title reaches the keys');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a background job still running is said under the title', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      mockClipboard(tester);
      final harness = _harness(extra: [jobsProvider.overrideWith((ref, id) => Stream.value(_jobs))]);
      await tester.pumpWidget(testApp(const ChatScreen(), overrides: harness.overrides));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final header = find.byType(ChatHeader);
      expect(find.descendant(of: header, matching: find.textContaining('1 background task')), findsOneWidget);
    });

    testWidgets('typing opens the composer: corners tighten, the model shows, then it folds', (tester) async {
      await screen(tester, const Size(390, 844));
      final row = find.byKey(const ValueKey('composer-model'));
      BorderRadiusGeometry? corners() => tester
          .widget<GlassSurface>(find.ancestor(of: find.byType(TextField), matching: find.byType(GlassSurface)).first)
          .borderRadius;
      final capsule = corners();
      final resting = tester.getSize(find.byType(Composer)).height;
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(corners(), isNot(capsule));
      expect(tester.getSize(find.byType(Composer)).height, greaterThan(resting));
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.text('Thinking depth'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tapAt(const Offset(195, 60));
      await tester.pumpAndSettle();
      expect(corners(), isNot(capsule), reason: 'it waited behind the sheet');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(corners(), capsule);
      expect(tester.getSize(find.byType(Composer)).height, resting);
    });

    testWidgets('the keyboard going down closes it, with the field still focused', (tester) async {
      await screen(tester, const Size(390, 844));
      BorderRadiusGeometry? corners() => tester
          .widget<GlassSurface>(find.ancestor(of: find.byType(TextField), matching: find.byType(GlassSurface)).first)
          .borderRadius;
      final capsule = corners();
      final resting = tester.getSize(find.byType(Composer)).height;
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      final field = tester.getSize(find.byType(TextField)).width;
      expect(find.byType(TextField), findsOneWidget);
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus?.hasFocus, isTrue);
      expect(corners(), capsule);
      expect(tester.getSize(find.byType(Composer)).height, resting);
      expect(tester.getSize(find.byType(TextField)).width, lessThan(field));
      // And tapping back in opens it again.
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(corners(), isNot(capsule));
    });

    testWidgets('a long wrapped draft stays on top at full width when the keyboard goes down', (tester) async {
      await screen(tester, const Size(390, 844));
      BorderRadiusGeometry? corners() => tester
          .widget<GlassSurface>(find.ancestor(of: find.byType(TextField), matching: find.byType(GlassSurface)).first)
          .borderRadius;
      final capsule = corners();
      final resting = tester.getSize(find.byType(Composer)).height;

      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();

      const longDraft = 'Put the KH Go SSH Manual into the Cat Nest’s own knowledge base under 05-Channels and Operations. The main index and current status overview both point to the new manual. The manual covers connection commands, how to update IPv6 after the phone changes networks, and';
      final controller = tester.widget<TextField>(find.byType(TextField)).controller!;
      controller.text = longDraft;
      await tester.pumpAndSettle();

      final openField = tester.getRect(find.byType(TextField));
      final openPlus = tester.getRect(find.byType(AttachButton));
      expect(openField.bottom, lessThanOrEqualTo(openPlus.top), reason: 'text sits above the keys row');

      // Keyboard animates down: the field must never narrow between the keys on any frame.
      for (final inset in [200.0, 100.0, 0.0]) {
        tester.view.viewInsets = FakeViewPadding(bottom: inset);
        await tester.pump(const Duration(milliseconds: 16));
        final field = tester.getRect(find.byType(TextField));
        final plus = tester.getRect(find.byType(AttachButton));
        expect(field.width, moreOrLessEquals(openField.width, epsilon: 0.5));
        expect(field.bottom, lessThanOrEqualTo(plus.top));
      }
      await tester.pumpAndSettle();
      expect(corners(), isNot(capsule));
      expect(tester.getRect(find.byType(TextField)).width, moreOrLessEquals(openField.width, epsilon: 0.5));
      expect(
        tester.getRect(find.byType(TextField)).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(AttachButton)).top),
      );

      // Losing focus completely also keeps the long draft on top at full width.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(corners(), isNot(capsule));
      expect(tester.getRect(find.byType(TextField)).width, moreOrLessEquals(openField.width, epsilon: 0.5));
      expect(
        tester.getRect(find.byType(TextField)).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(AttachButton)).top),
      );

      // Clearing the draft (e.g. after sending) folds it back into the single-row capsule.
      controller.clear();
      await tester.pumpAndSettle();
      expect(corners(), capsule);
      expect(tester.getSize(find.byType(Composer)).height, resting);
      expect(tester.getRect(find.byType(TextField)).width, lessThan(openField.width));
    });

    testWidgets('short single-line draft folds back; medium draft that would wrap between keys stays on top', (
      tester,
    ) async {
      await screen(tester, const Size(390, 844));
      BorderRadiusGeometry? corners() => tester
          .widget<GlassSurface>(find.ancestor(of: find.byType(TextField), matching: find.byType(GlassSurface)).first)
          .borderRadius;
      final capsule = corners();
      final resting = tester.getSize(find.byType(Composer)).height;
      final controller = tester.widget<TextField>(find.byType(TextField)).controller!;

      // Short single-line draft collapses cleanly when keyboard drops.
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      final openWidth = tester.getSize(find.byType(TextField)).width;
      controller.text = 'Hello';
      await tester.pumpAndSettle();
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(corners(), capsule);
      expect(tester.getSize(find.byType(Composer)).height, resting);
      expect(tester.getRect(find.byType(TextField)).left, greaterThan(tester.getRect(find.byType(AttachButton)).right));

      // Medium draft: fits on one wide line while open, but would wrap to two lines if squeezed between the keys.
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      controller.text = 'This is a medium-length draft that does not fit on one line but fits in a full-width row';
      await tester.pumpAndSettle();
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(corners(), isNot(capsule));
      expect(tester.getSize(find.byType(TextField)).width, moreOrLessEquals(openWidth, epsilon: 0.5));
      expect(
        tester.getRect(find.byType(TextField)).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(AttachButton)).top),
      );

      // Explicit newline while unfocused also opens onto the top row, then folds once cleared.
      FocusManager.instance.primaryFocus?.unfocus();
      controller.clear();
      await tester.pumpAndSettle();
      expect(corners(), capsule);
      controller.text = '第一行\n第二行';
      await tester.pumpAndSettle();
      expect(corners(), isNot(capsule));
      expect(
        tester.getRect(find.byType(TextField)).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(AttachButton)).top),
      );
      controller.clear();
      await tester.pumpAndSettle();
      expect(corners(), capsule);
      expect(tester.getSize(find.byType(Composer)).height, resting);
    });

    testWidgets('opening the model sheet while keyboard is down does not resurrect the keyboard on close', (
      tester,
    ) async {
      await screen(tester, const Size(390, 844));
      final controller = tester.widget<TextField>(find.byType(TextField)).controller!;
      final focus = tester.widget<TextField>(find.byType(TextField)).focusNode!;

      // Branch 1: while typing (keyboard up), dismissing the model sheet restores editor focus.
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      controller.text = 'Put the KH Go SSH Manual into the Cat Nest’s own knowledge base under 05-Channels and Operations. The main index and current status overview both point to the new manual. The manual covers connection commands, how to update IPv6 after the phone changes networks, and';
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('composer-model')));
      await tester.pumpAndSettle();
      expect(find.text('Thinking depth'), findsOneWidget);
      final whileTypingLogStart = tester.testTextInput.log.length;
      await tester.tapAt(const Offset(195, 60));
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isTrue);
      expect(
        tester.testTextInput.log.skip(whileTypingLogStart).map((c) => c.method),
        contains('TextInput.show'),
        reason: 'closing the sheet while typing restores the keyboard',
      );

      // Branch 2: Android hides the keyboard without blurring the field; opening & closing the
      // model sheet must NOT restore focus or send TextInput.show.
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isTrue);
      final openWidth = tester.getSize(find.byType(TextField)).width;

      await tester.tap(find.byKey(const ValueKey('composer-model')));
      await tester.pumpAndSettle();
      expect(find.text('Thinking depth'), findsOneWidget);
      final afterDismissLogStart = tester.testTextInput.log.length;
      await tester.tapAt(const Offset(195, 60));
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isFalse);
      expect(
        tester.testTextInput.log.skip(afterDismissLogStart).map((c) => c.method),
        isNot(contains('TextInput.show')),
        reason: 'dismissed keyboard must stay hidden after closing the model sheet',
      );
      expect(tester.getSize(find.byType(TextField)).width, moreOrLessEquals(openWidth, epsilon: 0.5));
      expect(
        tester.getRect(find.byType(TextField)).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(AttachButton)).top),
      );
    });

    testWidgets('a long draft written during a pending post-frame measurement still opens the composer', (
      tester,
    ) async {
      await screen(tester, const Size(390, 844));
      final controller = tester.widget<TextField>(find.byType(TextField)).controller!;
      final restingWidth = tester.getSize(find.byType(TextField)).width;

      // Queue an earlier post-frame callback that writes a wrapping draft after the short-draft
      // measurement has already been scheduled for the same frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        controller.text = 'This is a long draft written in the same post-frame as an already scheduled measurement callback; it must schedule a re-measurement for the next frame and keep the full-width expansion above.';
      });
      controller.text = 'Short draft';
      await tester.pumpAndSettle();

      expect(tester.getSize(find.byType(TextField)).width, greaterThan(restingWidth + 40));
      expect(
        tester.getRect(find.byType(TextField)).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(AttachButton)).top),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('the keys slide down evenly as it opens, no jump', (tester) async {
      await screen(tester, const Size(390, 844));
      final key = find.byKey(const ValueKey('composer-model'));
      expect(tester.getSize(find.byType(Composer)).height, greaterThan(0));
      await tester.tap(find.byType(TextField));
      await tester.pump();
      var last = tester.getSize(find.byType(Composer)).height;
      var largest = 0.0;
      for (var i = 0; i < 24; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        final now = tester.getSize(find.byType(Composer)).height;
        largest = largest > (now - last).abs() ? largest : (now - last).abs();
        last = now;
      }
      await tester.pumpAndSettle();
      expect(largest, lessThan(8), reason: 'the height moves a little every frame');
      final plus = tester.getRect(find.byType(AttachButton));
      final glass = tester.getRect(find.byType(Composer));
      // The same gap all round the second row: beside the pill and to the glass.
      expect(tester.getRect(key).left - plus.right, moreOrLessEquals(plus.left - glass.left, epsilon: 0.5));
      expect(glass.bottom - plus.bottom, moreOrLessEquals(plus.left - glass.left, epsilon: 0.5));
      expect(tester.getRect(key).center.dy, moreOrLessEquals(plus.center.dy, epsilon: 0.5));
      expect(tester.getRect(key).width, lessThan(160), reason: 'as wide as its words, the rest left free');
      expect(tester.getRect(key).top, greaterThan(tester.getRect(find.byType(TextField)).top));
    });

    testWidgets('the model pill grows with large text instead of spilling', (tester) async {
      await tester.pumpWidget(
        testApp(
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(4)),
              child: Scaffold(
                body: Center(
                  child: ComposerModelPill(selection: testCatalog.defaultSelection, onSelected: (_) {}),
                ),
              ),
            ),
          ),
          overrides: _harness().overrides,
        ),
      );
      await tester.pump();
      final pill = tester.getRect(find.byKey(const ValueKey('composer-model')));
      final words = tester.getRect(find.byType(RichText).last);
      expect(pill.height, greaterThan(36));
      expect(pill.height, words.height, reason: 'as tall as its words, whatever room it is given');
      expect(pill.top, lessThanOrEqualTo(words.top));
      expect(pill.bottom, greaterThanOrEqualTo(words.bottom));
    });

    testWidgets('a wide window keeps its chip', (tester) async {
      await screen(tester, const Size(900, 800));
      expect(find.byType(ModelChip), findsOneWidget);
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('composer-model')), findsNothing, reason: 'the chip says it');
    });
  });

  group('the composer\'s gaps', () {
    // Something taller than a key beside the send key, as the context ring can be.
    Future<FocusNode> composer(WidgetTester tester) async {
      usePhoneView(tester);
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: Composer(
                controller: TextEditingController(),
                focusNode: focus,
                connected: true,
                running: false,
                onSend: () {},
                onStop: () {},
                leading: AttachButton(onPressed: () {}),
                accessory: const SizedBox(key: Key('ring'), width: 50, height: 44),
                footer: const SizedBox(key: Key('pill'), width: 100, height: 36),
              ),
            ),
          ),
        ),
      );
      return focus;
    }

    void even(WidgetTester tester, {required bool open}) {
      final glass = tester.getRect(find.byType(Composer));
      final plus = tester.getRect(find.byType(AttachButton));
      final side = plus.left - glass.left;
      expect(glass.bottom - plus.bottom, moreOrLessEquals(side, epsilon: 0.5), reason: 'below the keys');
      if (!open) expect(plus.top - glass.top, moreOrLessEquals(side, epsilon: 0.5), reason: 'above them');
      final ring = tester.getRect(find.byKey(const Key('ring')));
      expect(ring.center.dy, moreOrLessEquals(plus.center.dy, epsilon: 0.5), reason: 'one centre line');
      if (open) {
        final pill = tester.getRect(find.byKey(const Key('pill')));
        expect(pill.center.dy, moreOrLessEquals(plus.center.dy, epsilon: 0.5), reason: 'one centre line');
        expect(pill.left - plus.right, moreOrLessEquals(side, epsilon: 0.5), reason: 'beside the pill');
      }
    }

    testWidgets('are even at rest and open, with something tall beside the key', (tester) async {
      final focus = await composer(tester);
      even(tester, open: false);
      focus.requestFocus();
      await tester.pumpAndSettle();
      even(tester, open: true);
      focus.unfocus();
      await tester.pumpAndSettle();
      even(tester, open: false);
    });

    testWidgets('inline mention chips measure cleanly and keep long drafts on top when unfocused', (tester) async {
      usePhoneView(tester);
      final input = MentionTextController();
      final focus = FocusNode();
      addTearDown(input.dispose);
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: Composer(
                controller: input,
                focusNode: focus,
                connected: true,
                running: false,
                onSend: () {},
                onStop: () {},
                leading: AttachButton(onPressed: () {}),
                accessory: const SizedBox(key: Key('ring'), width: 56, height: 36),
                footer: const SizedBox(key: Key('pill'), width: 100, height: 36),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final restingWidth = tester.getSize(find.byType(TextField)).width;

      // One short mention chip stays inside the single-row capsule.
      input.value = const TextEditingValue(text: '@', selection: TextSelection.collapsed(offset: 1));
      input.insertMention('@lib/main.dart', start: 0, end: 1);
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(TextField)).width, moreOrLessEquals(restingWidth, epsilon: 0.5));

      // Adding enough text to wrap beside the keys opens onto the top row without error.
      input.text = '@lib/main.dart Please also look into the issue where long text automatically goes to the top full-width layout after the keyboard is dismissed in the input field.';
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(TextField)).width, greaterThan(restingWidth + 60));
      expect(
        tester.getRect(find.byType(TextField)).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(AttachButton)).top),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'narrowing the single-row space (e.g. context ring appearing) lifts a wrapping draft onto the top row',
      (tester) async {
        usePhoneView(tester);
        final input = TextEditingController(text: 'This sentence fits exactly on one row when it does not wrap');
        final focus = FocusNode();
        final showRing = ValueNotifier(false);
        addTearDown(input.dispose);
        addTearDown(focus.dispose);
        addTearDown(showRing.dispose);
        await tester.pumpWidget(
          testApp(
            Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: ValueListenableBuilder<bool>(
                  valueListenable: showRing,
                  builder: (context, hasRing, _) => Composer(
                    controller: input,
                    focusNode: focus,
                    connected: true,
                    running: false,
                    onSend: () {},
                    onStop: () {},
                    leading: AttachButton(onPressed: () {}),
                    accessory: hasRing ? const SizedBox(key: Key('ring'), width: 64, height: 36) : null,
                    footer: const SizedBox(key: Key('pill'), width: 100, height: 36),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        // Without the ring, the draft fits on one row beside the + button.
        expect(
          tester.getRect(find.byType(TextField)).left,
          greaterThan(tester.getRect(find.byType(AttachButton)).right),
        );

        // Once the context ring appears and shrinks the single-row width, the draft wraps and lifts onto the top row.
        showRing.value = true;
        await tester.pumpAndSettle();
        expect(
          tester.getRect(find.byType(TextField)).bottom,
          lessThanOrEqualTo(tester.getRect(find.byType(AttachButton)).top),
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('long voice dictation opens onto the top row without showing the footer until dictation stops', (
      tester,
    ) async {
      usePhoneView(tester);
      final input = MentionTextController();
      final focus = FocusNode();
      final bridge = FakeVoiceBridge();
      final voice = VoiceInputController(input: input, bridge: bridge, client: () => null, observeLifecycle: false);
      addTearDown(input.dispose);
      addTearDown(focus.dispose);
      addTearDown(voice.dispose);
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: Composer(
                controller: input,
                focusNode: focus,
                connected: true,
                running: false,
                onSend: () {},
                onStop: () {},
                leading: AttachButton(onPressed: () {}),
                voice: voice,
                footer: const SizedBox(key: Key('pill'), width: 100, height: 36),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final restingWidth = tester.getSize(find.byType(TextField)).width;

      await voice.start();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      bridge.emit(const VoicePartial('This is long content entered via voice dictation, used to verify that after dictation exceeds one line the input field also automatically lifts the text to display across a full row above'));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(tester.getSize(find.byType(TextField)).width, greaterThan(restingWidth + 40));
      expect(find.byKey(const Key('pill')), findsNothing, reason: 'footer stays hidden while dictating');

      bridge.emit(const VoiceFinal('This is long content entered via voice dictation, used to verify that after dictation exceeds one line the input field also automatically lifts the text to display across a full row above'));
      bridge.emit(const VoiceEnd());
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(tester.getSize(find.byType(TextField)).width, greaterThan(restingWidth + 40));
      expect(find.byKey(const Key('pill')), findsOneWidget, reason: 'footer returns once dictation finishes');
      expect(
        tester.getRect(find.byType(TextField)).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(AttachButton)).top),
      );
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('glass over a web page does not blur what it cannot see', (tester) async {
    await tester.pumpWidget(
      testApp(
        const Column(
          children: [
            GlassSurface(tier: GlassTier.chrome, child: SizedBox.square(dimension: 40)),
            GlassOverNativeView(
              child: GlassSurface(
                tier: GlassTier.chrome,
                child: SizedBox.square(key: Key('web'), dimension: 40),
              ),
            ),
          ],
        ),
      ),
    );
    expect(find.byType(BackdropFilter), findsOneWidget, reason: 'the first one only');
    expect(find.ancestor(of: find.byKey(const Key('web')), matching: find.byType(BackdropFilter)), findsNothing);
  });

  group('sliding glass', () {
    testWidgets('fades to glass when it lands and stops sampling when it moves', (tester) async {
      final motion = AnimationController(vsync: const TestVSync());
      addTearDown(motion.dispose);
      await tester.pumpWidget(
        testApp(
          SlidingGlass(
            motion: motion,
            tier: GlassTier.sheet,
            borderRadius: BorderRadius.zero,
            child: const SizedBox.square(key: Key('inside'), dimension: 50),
          ),
        ),
      );
      double settled() => tester.widget<GlassSurface>(find.byType(GlassSurface)).settled!;
      final inside = tester.element(find.byKey(const Key('inside')));
      expect(settled(), 0);
      motion.value = 0.5;
      await tester.pump();
      expect(settled(), 0, reason: 'moving: no sampling');
      motion.value = 1;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(settled(), inExclusiveRange(0, 1), reason: 'landing fades, it does not cut');
      await tester.pumpAndSettle();
      expect(settled(), 1);
      motion.value = 0.9;
      await tester.pump();
      expect(settled(), 0, reason: 'moving: no sampling from the first frame');
      expect(tester.widget<BackdropFilter>(find.byType(BackdropFilter)).enabled, isFalse);
      await tester.pump(const Duration(milliseconds: 40));
      expect(settled(), 0, reason: 'the moving panel stays opaque');
      await tester.pumpAndSettle();
      expect(settled(), 0);
      expect(tester.element(find.byKey(const Key('inside'))), same(inside), reason: 'content is not rebuilt');
    });
  });

  group('the panel', () {
    Future<List<DrawerDestination>> panel(WidgetTester tester, {ChatHarness? harness}) async {
      usePhoneView(tester);
      mockClipboard(tester);
      final opened = <DrawerDestination>[];
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: SizedBox(
              width: 334,
              child: ConversationPanel(sessionId: 's1', onOpen: opened.add),
            ),
          ),
          overrides: (harness ?? _harness()).overrides,
        ),
      );
      await tester.pump();
      return opened;
    }

    testWidgets('opens on Info, with the whole title', (tester) async {
      await panel(tester);
      expect(find.byType(ConversationOverview), findsOneWidget);
      expect(find.text('Fix the duplicate login submission issue and add regression tests'), findsOneWidget);
      expect(find.byKey(const ValueKey('overview-model')), findsOneWidget);
    });

    testWidgets('before the conversation has loaded, Info shows the title the list knows', (tester) async {
      final harness = _harness(states: {'s1': const ChatState(loading: true)});
      harness.sessions.listed = [
        SessionSummary(
          sessionId: 's1',
          updatedAt: DateTime(2026, 10, 23),
          running: false,
          blank: false,
          agentAvailable: false,
          projections: const SessionProjections(1, {'title': 'Title in list'}),
        ),
      ];
      await panel(tester, harness: harness);
      await tester.pump();
      expect(find.text('Title in list'), findsOneWidget);
    });

    for (final (mode, opens) in [(SubagentMode.oneShot, false), (SubagentMode.continuable, true)]) {
      testWidgets('a ${mode.name} subagent ${opens ? 'can' : 'cannot'} change model from Info', (tester) async {
        await panel(
          tester,
          harness: _harness(
            extra: [
              subagentParentProvider.overrideWith(
                (ref, id) => SubagentParent(
                  address: SubagentAddress(parentSessionId: 'p', childSessionId: id, mode: mode),
                  label: 'Subagent',
                  parentTitle: 'Parent',
                ),
              ),
            ],
          ),
        );
        expect(find.byKey(const ValueKey('overview-plan')), opens ? findsOneWidget : findsNothing);
        await tester.tap(find.byKey(const ValueKey('overview-model')), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(find.text('Manage model'), opens ? findsOneWidget : findsNothing);
      });
    }

    for (final (turnsOneShot, picks) in [(false, 1), (true, 0)]) {
      testWidgets('a model picked after the conversation ${turnsOneShot ? 'turned out' : 'did not turn out'} '
          'one-shot: $picks set', (tester) async {
        var mode = SubagentMode.continuable;
        final harness = _harness(
          extra: [
            subagentParentProvider.overrideWith(
              (ref, id) => SubagentParent(
                address: SubagentAddress(parentSessionId: 'p', childSessionId: id, mode: mode),
                label: 'Subagent',
                parentTitle: 'Parent',
              ),
            ),
          ],
        );
        await panel(tester, harness: harness);
        await tester.tap(find.byKey(const ValueKey('overview-model')));
        await tester.pumpAndSettle();
        if (turnsOneShot) {
          mode = SubagentMode.oneShot;
          ProviderScope.containerOf(tester.element(find.byType(ConversationOverview)))
              .invalidate(subagentParentProvider);
          await tester.pump();
        }
        await tester.tap(find.text('V41 Flash'));
        await tester.pumpAndSettle();
        expect(harness.controllers['s1']!.models, hasLength(picks));
      });
    }

    testWidgets('a plugin\'s conversation action is a row on 信息, signed with its name', (tester) async {
      await panel(
        tester,
        harness: _harness(
          extra: [
            nativeSessionActionsProvider.overrideWithValue(const [
              NativeAction(package: 'toolbox', surface: NativeSurface.sessionActions, id: 'mark', label: 'Mark this conversation'),
            ]),
          ],
        ),
      );
      final row = find.byKey(const ValueKey('overview-action|toolbox|mark'));
      expect(row, findsOneWidget);
      expect(find.descendant(of: row, matching: find.text('Mark this conversation')), findsOneWidget);
      expect(find.descendant(of: row, matching: find.text('toolbox')), findsOneWidget);
    });

    testWidgets('a long action label at a large text size stays inside its row', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await panel(
        tester,
        harness: _harness(
          extra: [
            nativeSessionActionsProvider.overrideWithValue(const [
              NativeAction(
                package: 'toolbox',
                surface: NativeSurface.sessionActions,
                id: 'mark',
                label: 'one two three four five six seven eight nine ten one two',
              ),
            ]),
          ],
        ),
      );
      final row = find.byKey(const ValueKey('overview-action|toolbox|mark'));
      final name = find.descendant(of: row, matching: find.text('toolbox'));
      expect(tester.getTopRight(name).dx, lessThanOrEqualTo(tester.getTopRight(row).dx));
    });

    testWidgets('a panel that asked only for its plugin page stays out of Plugins', (tester) async {
      await panel(
        tester,
        harness: _harness(
          extra: [
            nativePanelsProvider.overrideWithValue(const [
              NativePanel(package: 'toolbox', id: 'about', title: 'Status', placement: {DshGoPanel.pluginPage}),
            ]),
          ],
        ),
      );
      await tester.tap(find.text('Plugins').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pane-find-plugins')), findsOneWidget);
    });

    testWidgets('Plugins is there with no plugins, and says where they come from', (tester) async {
      final opened = await panel(tester);
      await tester.tap(find.text('Plugins'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ConversationOverview), findsNothing);
      expect(find.text('This conversation does not have a plugin panel yet'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('pane-find-plugins')));
      expect(opened, [DrawerDestination.plugins]);
    });

    Future<void> withPanels(WidgetTester tester, List<NativePanel> panels) async {
      usePhoneView(tester);
      mockClipboard(tester);
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: SizedBox(
              width: 334,
              child: ConversationPanel(sessionId: 's1', onOpen: (_) {}),
            ),
          ),
          overrides: [..._harness().overrides, nativePanelsProvider.overrideWithValue(panels)],
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Plugins').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('several plugin panels get a row, whichever place they asked for', (tester) async {
      await withPanels(tester, const [
        NativePanel(package: 'a', id: 'chat', title: 'Tools', placement: {DshGoPanel.chatPanel}),
        NativePanel(package: 'a', id: 'tab', title: 'Stats', placement: {DshGoPanel.sessionTab}),
        NativePanel(package: 'b', id: 'all', title: 'All', placement: {DshGoPanel.features}),
      ]);
      expect(find.byKey(const ValueKey('pane-native|a|chat')), findsOneWidget);
      expect(find.byKey(const ValueKey('pane-native|a|tab')), findsOneWidget);
      expect(find.byKey(const ValueKey('pane-native|b|all')), findsOneWidget);
    });

    testWidgets('one plugin panel fills it, no row', (tester) async {
      await withPanels(tester, const [
        NativePanel(package: 'a', id: 'chat', title: 'Tools', placement: {DshGoPanel.chatPanel}),
      ]);
      expect(find.byKey(const ValueKey('pane-native|a|chat')), findsNothing);
      expect(find.text('This conversation does not have a plugin panel yet'), findsNothing);
    });

    testWidgets('every shortcut ticked on a narrow phone still fits', (tester) async {
      SharedPreferences.setMockInitialValues({
        QuickPanelController.itemsKey: [for (final d in DrawerDestination.values) d.name],
      });
      usePhoneView(tester);
      mockClipboard(tester);
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: SizedBox(
              width: 264,
              child: ConversationPanel(sessionId: 's1', onOpen: (_) {}),
            ),
          ),
          overrides: _harness().overrides,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Info leads with the basics, and has a card only for what the conversation has', (tester) async {
      await panel(tester);
      for (final key in ['overview-title', 'overview-elapsed', 'overview-speed', 'overview-context', 'overview-plan']) {
        expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
      }
      expect(find.text('Thinking depth'), findsOneWidget);
      for (final card in ['Progress', 'Background tasks', 'Subagent']) {
        expect(find.text(card), findsNothing, reason: card);
      }
    });

    testWidgets('the title opens renaming; plan mode switches from Info', (tester) async {
      final harness = _harness();
      await panel(tester, harness: harness);
      await tester.tap(find.byKey(const ValueKey('overview-plan')));
      await tester.pump();
      expect(harness.controllers['s1']!.commandLines, ['/plan']);
      await tester.tap(find.byKey(const ValueKey('overview-title')));
      await tester.pumpAndSettle();
      expect(find.text('Rename conversation'), findsOneWidget);
    });

    testWidgets('a figure opens its tab', (tester) async {
      await panel(tester, harness: _harness(states: {'s1': conversationState()}));
      await tester.tap(find.byKey(const ValueKey('overview-files')));
      await pumpFrames(tester, 8);
      expect(find.byType(ChangesTab), findsOneWidget);
    });

    testWidgets('Info shows the goal and what is left to do, not what is done', (tester) async {
      await panel(
        tester,
        harness: _harness(
          panels: const SessionPanels(
            goal: SessionGoal(objective: 'Fix duplicate login submissions', phase: 'active', roundsStarted: 2, maxRounds: 8),
            todos: [TodoItem('Read code', 'completed'), TodoItem('Run tests', 'in_progress'), TodoItem('Write docs', 'pending')],
          ),
        ),
      );
      expect(find.text('Progress'), findsOneWidget);
      expect(find.text('Fix duplicate login submissions'), findsOneWidget);
      expect(find.text('In progress · Round 2 / 8'), findsOneWidget);
      expect(find.text('1/3'), findsOneWidget);
      expect(find.text('Run tests'), findsOneWidget);
      expect(find.text('Write docs'), findsOneWidget);
      expect(find.text('Read code'), findsNothing);
    });

    testWidgets('Info lists the background jobs; their title opens the Background tab', (tester) async {
      await panel(tester, harness: _harness(extra: [jobsProvider.overrideWith((ref, id) => Stream.value(_jobs))]));
      await tester.pump();
      expect(find.text('npm run dev'), findsOneWidget);
      expect(find.text('flutter test'), findsOneWidget);
      await tester.tap(find.text('1 running'));
      await pumpFrames(tester, 8);
      expect(find.byType(JobsTab), findsOneWidget);
    });

    testWidgets('a full Info at a large text size still lays out', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await panel(
        tester,
        harness: _harness(
          states: {'s1': conversationState()},
          panels: const SessionPanels(
            goal: SessionGoal(objective: 'Fix duplicate login submissions, and make tests cover rapid clicks and weak networks', phase: 'blocked', blockedReason: 'Wait for tests'),
            planActive: true,
            todos: [
              TodoItem('One', 'in_progress'),
              TodoItem('Two', 'pending'),
              TodoItem('Three', 'pending'),
              TodoItem('Four', 'pending'),
            ],
          ),
          extra: [jobsProvider.overrideWith((ref, id) => Stream.value(_jobs))],
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('1 todo remaining'),
        200,
        scrollable: find.descendant(of: find.byType(ConversationOverview), matching: find.byType(Scrollable)),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('its foot opens the shortcuts', (tester) async {
      final opened = await panel(tester);
      await tester.tap(find.byKey(const ValueKey('quick-panel-settings')));
      expect(opened, [DrawerDestination.settings]);
    });
  });

  test('every tab of the page is a registered pane', () {
    for (final tab in SessionTab.values) {
      expect(ConversationPane.ofTab(tab).tab, tab);
    }
  });
}
