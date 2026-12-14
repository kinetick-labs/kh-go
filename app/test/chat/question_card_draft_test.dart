import 'dart:ui' show CheckedState, Tristate;

import 'package:dsh_app/ui/chat/widgets/question_card.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

const request = UserQuestionRequest(
  eventId: 'q1',
  sessionId: 's1',
  questions: [
    UserQuestion(
      id: 'db',
      question: 'Database',
      options: [QuestionOption('PostgreSQL', null), QuestionOption('SQLite', null)],
    ),
  ],
);

Future<void> _fillCustom(WidgetTester tester, List<QuestionAnswer> answers) async {
  await tester.pumpWidget(
    testApp(
      Scaffold(
        body: QuestionCard(request: request, onAnswer: (_, value) async => answers.addAll(value)),
      ),
    ),
  );
  await tester.tap(find.text('Other answers'));
  await pumpFrames(tester);
  await tester.enterText(find.byType(TextField), '  Keep old data ');
  await tester.pump();
}

void main() {
  setUpAll(loadTestFonts);
  testWidgets('selection and custom text survive scrolling and route remount', (tester) async {
    usePhoneView(tester);
    final bucket = PageStorageBucket();
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    List<QuestionAnswer>? answers;
    Widget page({bool show = true}) => testApp(
      Scaffold(
        body: PageStorage(
          bucket: bucket,
          child: show
              ? ListView.builder(
                  controller: scroll,
                  reverse: true,
                  itemCount: 31,
                  itemBuilder: (_, i) => i == 0
                      ? QuestionCard(
                          request: request,
                          onAnswer: (_, value) async {
                            answers = value;
                          },
                        )
                      : SizedBox(height: 90, child: Text('Message $i')),
                )
              : const SizedBox(),
        ),
      ),
    );
    await tester.pumpWidget(page());
    await tester.tap(find.text('PostgreSQL'));
    await tester.tap(find.text('Other answers'));
    await pumpFrames(tester, 4);
    await tester.enterText(find.byType(TextField), 'Additional notes');
    FocusManager.instance.primaryFocus?.unfocus();
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    scroll.jumpTo(0);
    await tester.pump();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Additional notes');
    await tester.pumpWidget(page(show: false));
    await tester.pumpWidget(page());
    await tester.pump();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Additional notes');
    await tester.tap(find.text('Submit'));
    await tester.pump();
    expect(answers!.single.selected, ['PostgreSQL']);
    expect(answers!.single.custom, 'Additional notes');
  });

  testWidgets('changing a single choice keeps custom text visible and submits both', (tester) async {
    final answers = <QuestionAnswer>[];
    await _fillCustom(tester, answers);
    for (final option in ['PostgreSQL', 'SQLite']) {
      await tester.tap(find.text(option));
      await pumpFrames(tester);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '  Keep old data ');
    }
    await tester.tap(find.text('Submit'));
    await tester.pump();
    expect(answers.single.selected, ['SQLite']);
    expect(answers.single.custom, 'Keep old data');
  });

  testWidgets('a manually collapsed draft neither enables submit nor accompanies a choice', (tester) async {
    final answers = <QuestionAnswer>[];
    await _fillCustom(tester, answers);
    final submit = find.widgetWithText(FilledButton, 'Submit');
    expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
    await tester.tap(find.text('Other answers'));
    await pumpFrames(tester);
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    await tester.tap(find.text('SQLite'));
    await tester.pump();
    await tester.tap(submit);
    await tester.pump();
    expect(answers.single.selected, ['SQLite']);
    expect(answers.single.custom, isNull);
  });

  testWidgets('single choice exposes checked, exclusive, enabled and tap semantics', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: QuestionCard(request: request, onAnswer: (_, _) async {}),
        ),
      ),
    );
    await tester.tap(find.text('PostgreSQL'));
    await tester.pump();
    final node = tester.getSemantics(find.text('PostgreSQL'));
    final flags = node.flagsCollection;
    expect(flags.isChecked, CheckedState.isTrue);
    expect(flags.isInMutuallyExclusiveGroup, isTrue);
    expect(flags.isEnabled, Tristate.isTrue);
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    semantics.dispose();
  });
}
