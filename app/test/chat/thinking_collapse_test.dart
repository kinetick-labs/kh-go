// The expanded thinking body itself is also a collapse target: tapping it is equivalent to tapping the header again — back to three lines
// Live window (thinking) or inline preview (turn finished). Links in the body, translation toggle button
// It is a more inner gesture target and must not be swallowed by collapse.
//
// The body has its own text selection (SelectionArea); the selection area also installs a tap gesture itself, and it's more
// The outer wrapper touches the pointer first; the control therefore wraps the selection area **outside** the collapse gesture (see
// thinking_pill.dart's _CollapsibleReasoningBody). Here it uses the real tap path
// Verify; do not call the callback directly.

import 'dart:ui' as ui;

import 'package:dsh_app/links/app_links.dart';
import 'package:dsh_app/links/page_links.dart';
import 'package:dsh_app/state/cot_translation_state.dart';
import 'package:dsh_app/state/sessions_state.dart';
import 'package:dsh_app/ui/chat/render/markdown_body.dart';
import 'package:dsh_app/ui/chat/widgets/thinking_pill.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

const _reasoning = 'First thought: first check whether the button is disabled during the request.\n\nSecond: then add a double-tap test.';
const _preview = 'First thought: first confirm whether the button is disabled during the request.';

const _english = 'The user wants double taps on the login button to send one request.';
const _translated = 'The user wants only one request to be sent when the login button is tapped repeatedly.';
const _limits = CotTranslationLimits(
  maxTextChars: 4000,
  provider: 'bing',
  targetLanguage: 'auto',
  availableProviders: ['bing', 'google'],
);

Widget _app(ThinkingPill pill) => testApp(
  Scaffold(
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Align(alignment: Alignment.topLeft, child: pill),
      ),
    ),
  ),
);

Finder get _body => find.byType(MarkdownBody);
Finder get _ticker => find.byType(ThinkingTicker);

Future<void> _expand(WidgetTester tester, {bool active = false}) async {
  await tester.tap(find.text(active ? 'Thinking' : 'Thinking'));
  await pumpFrames(tester, 6);
}

/// Center point of a [label] text run in the body (measured from the layout box, not guessed coordinates).
Offset _labelCenter(WidgetTester tester, String label) {
  final paragraph = tester.renderObject<RenderParagraph>(
    find.descendant(
      of: _body,
      matching: find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains(label)),
    ),
  );
  final text = paragraph.text.toPlainText();
  final start = text.indexOf(label);
  final box = paragraph
      .getBoxesForSelection(TextSelection(baseOffset: start, extentOffset: start + label.length))
      .first;
  return paragraph.localToGlobal(Offset((box.left + box.right) / 2, (box.top + box.bottom) / 2));
}

void main() {
  setUpAll(loadTestFonts);

  testWidgets('tapping the open body folds back to the live window while thinking', (tester) async {
    await tester.pumpWidget(_app(const ThinkingPill(reasoning: _reasoning, active: true)));
    await pumpFrames(tester, 4);
    expect(_ticker, findsOneWidget);

    await _expand(tester, active: true);
    expect(_body, findsOneWidget);
    expect(_ticker, findsNothing);

    await tester.tapAt(tester.getCenter(_body));
    await pumpFrames(tester, 8);
    expect(_ticker, findsOneWidget);
    expect(_body, findsNothing);
  });

  testWidgets('tapping the open body after the turn returns to the inline preview', (tester) async {
    await tester.pumpWidget(_app(const ThinkingPill(reasoning: _reasoning)));
    await pumpFrames(tester, 2);
    expect(find.text(_preview), findsOneWidget);

    await _expand(tester);
    expect(_body, findsOneWidget);
    expect(_ticker, findsNothing);

    await tester.tapAt(tester.getCenter(_body));
    await pumpFrames(tester, 8);
    expect(_body, findsNothing);
    expect(find.text(_preview), findsOneWidget);
  });

  testWidgets('the header still toggles the body on its own', (tester) async {
    await tester.pumpWidget(_app(const ThinkingPill(reasoning: _reasoning)));
    await pumpFrames(tester, 2);

    await _expand(tester);
    expect(_body, findsOneWidget);

    // Nod head again: collapse.
    await tester.tap(find.text('Thinking'));
    await pumpFrames(tester, 8);
    expect(_body, findsNothing);
    expect(find.text(_preview), findsOneWidget);

    // It can still be reopened.
    await _expand(tester);
    expect(_body, findsOneWidget);
  });

  testWidgets('a link in the open body opens its page and does not fold the body', (tester) async {
    final links = AppLinks();
    final router = LinkRouter(links.links, grace: Duration.zero);
    final opened = <String>[];
    addTearDown(() {
      router.dispose();
      links.dispose();
    });
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: SafeArea(
            child: Stack(
              children: [
                const LinkHost(),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: ThinkingPill(reasoning: 'Take a look at [Open phone control](dshgo://open/phone) first, then decide.\n\nSecond paragraph.'),
                ),
              ],
            ),
          ),
        ),
        overrides: [
          linkRouterProvider.overrideWithValue(router),
          pageLinkResolverProvider.overrideWithValue((id, _) {
            opened.add(id);
            return Scaffold(body: Text('page $id'));
          }),
        ],
      ),
    );
    await pumpFrames(tester, 2);
    await _expand(tester);

    await tester.tapAt(_labelCenter(tester, 'Open phone control'));
    await tester.pumpAndSettle();
    expect(opened, ['phone']);
    expect(find.text('page phone'), findsOneWidget);

    // The link swallowed this tap: go back up; the reasoning body is still expanded.
    Navigator.of(tester.element(find.text('page phone'))).pop();
    await tester.pumpAndSettle();
    expect(_body, findsOneWidget);
    expect(_ticker, findsNothing);
  });

  testWidgets('the translate chip toggles in place and does not fold the body', (tester) async {
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: ThinkingPill(reasoning: _english),
            ),
          ),
        ),
        overrides: [
          currentSessionProvider.overrideWith(() => FixedSession('s1')),
          cotTranslationProvider.overrideWith((ref) async => _limits),
          reasoningTranslatorProvider.overrideWithValue((text, {required limits, sessionId}) async => _translated),
        ],
      ),
    );
    await pumpFrames(tester, 2);
    await _expand(tester);
    expect(find.text('Translate'), findsOneWidget);

    await tester.tap(find.text('Translate'));
    await pumpFrames(tester, 4);
    expect(find.text(_translated), findsOneWidget);
    // The toolbar is not part of the collapse gesture: switching the translation will not collapse the body.
    expect(_body, findsOneWidget);
    expect(_ticker, findsNothing);

    await tester.tap(find.text('View original'));
    await pumpFrames(tester, 2);
    expect(find.textContaining('double taps'), findsOneWidget);
    expect(_body, findsOneWidget);
  });

  testWidgets('the open body advertises a collapse action; the header keeps its expanded flag', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(const ThinkingPill(reasoning: 'Only one thought.')));
    await pumpFrames(tester, 2);

    final collapsed = tester.getSemantics(find.text('Thinking')).getSemanticsData();
    expect(collapsed.flagsCollection.isExpanded, ui.Tristate.isFalse);

    await _expand(tester);
    final header = tester.getSemantics(find.text('Thinking')).getSemanticsData();
    expect(header.flagsCollection.isButton, isTrue);
    expect(header.flagsCollection.isExpanded, ui.Tristate.isTrue);

    final bodySemantics = find.byWidgetPredicate((w) => w is Semantics && w.properties.hint == 'Collapse');
    expect(bodySemantics, findsOneWidget);
    final data = tester.getSemantics(bodySemantics).getSemanticsData();
    expect(data.flagsCollection.isButton, isTrue);
    expect(data.hasAction(SemanticsAction.tap), isTrue);
    expect(data.hint, 'Collapse');
    handle.dispose();
  });

  testWidgets('dragging the open body scrolls the list instead of folding', (tester) async {
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: ListView(
            children: [
              const ThinkingPill(reasoning: _reasoning),
              for (var i = 0; i < 20; i++) SizedBox(height: 100, child: Text('row $i')),
            ],
          ),
        ),
      ),
    );
    await pumpFrames(tester, 2);
    await _expand(tester);
    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable).first);
    expect(scrollable.position.pixels, 0);

    // Start dragging from a point in the body that is known to land on text (doesn't verify the finder's render box:
    // The MarkdownBody finder lands on the wrapper layer and does not participate in matching).
    await tester.dragFrom(tester.getTopLeft(_body) + const Offset(120, 12), const Offset(0, -40));
    await pumpFrames(tester, 8);
    expect(scrollable.position.pixels, greaterThan(0));
    // Dragging should not be treated as a tap: the body is still expanded.
    expect(_body, findsOneWidget);
    expect(_ticker, findsNothing);
  });
}
