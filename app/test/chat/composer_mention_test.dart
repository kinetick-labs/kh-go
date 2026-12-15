// `@` references in the composer: the grammar, chips that edit as one unit,
// and the bubble that shows them after sending.

import 'package:dsh_app/ui/chat/composer.dart';
import 'package:dsh_app/ui/chat/mention/mention_chip.dart';
import 'package:dsh_app/ui/chat/mention/mention_syntax.dart';
import 'package:dsh_app/ui/chat/mention/mention_text_controller.dart';
import 'package:dsh_app/ui/chat/secret_mask.dart';
import 'package:dsh_app/ui/chat/widgets/attachments.dart';
import 'package:dsh_app/ui/chat/widgets/user_bubble.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

final _login = formatSessionMention('login', 'Fix login] issue');

void main() {
  setUpAll(loadTestFonts);

  group('grammar', () {
    test('tokens from raw text', () {
      final file = MentionToken.fromRaw('@lib/main.dart', 3)!;
      expect((file.kind, file.label, file.start, file.end), (MentionKind.file, 'main.dart', 3, 17));
      final folder = MentionToken.fromRaw('@lib/ui/', 0)!;
      expect((folder.kind, folder.label), (MentionKind.folder, 'ui/'));
      final quoted = MentionToken.fromRaw('@"lib/ui/login page.dart"', 0)!;
      expect(quoted.label, 'login page.dart');
      final openFolder = MentionToken.fromRaw('@"my dir/', 0)!;
      expect((openFolder.kind, openFolder.label), (MentionKind.folder, 'my dir/'));
      final session = MentionToken.fromRaw(_login, 0)!;
      expect((session.kind, session.label), (MentionKind.session, 'Fix login] issue'));
      expect(MentionToken.fromRaw('@', 0), isNull);
    });

    test('a sent message: wire, echoed labels, paths, not emails or words', () {
      final text =
          'Check @lib/main.dart, $_login and @Fix login] issue and also @"my dir/ '
          'Send to a@b.com @everyone @README.md.';
      final tokens = parseMessageMentions(text, labels: ['Fix login] issue']);
      expect(
        [for (final t in tokens) (t.kind, t.label)],
        [
          (MentionKind.file, 'main.dart'),
          (MentionKind.session, 'Fix login] issue'),
          (MentionKind.session, 'Fix login] issue'),
          (MentionKind.folder, 'my dir/'),
          (MentionKind.file, 'README.md'),
        ],
      );
      // Trailing punctuation stays text.
      expect(text.substring(tokens.first.start, tokens.first.end), '@lib/main.dart');
      expect(text.substring(tokens.last.start, tokens.last.end), '@README.md');
    });

    test('the @ word at the caret', () {
      expect(activeMentionQuery('Look at @ma', 11)?.query, 'ma');
      expect(activeMentionQuery('Look at @ma', 11)?.start, 8);
      expect(activeMentionQuery('@', 1)?.query, '');
      expect(activeMentionQuery('@"my fi', 7)?.quoted, isTrue);
      expect(activeMentionQuery('@lib/', 5)?.pathOnly, isTrue);
      expect(activeMentionQuery('a@b', 3), isNull);
      expect(activeMentionQuery('@ma x', 5), isNull);
      expect(activeMentionQuery('First line @a\nSecond line', 9), isNull);
      // Right after a chip: not a new query.
      const text = '@lib/main.dart';
      expect(activeMentionQuery(text, text.length, tokens: [MentionToken.fromRaw(text, 0)!]), isNull);
    });

    test('fuzzy: prefix, word start, substring, in order', () {
      final prefix = fuzzyScore('main.dart', 'ma')!;
      final word = fuzzyScore('login_main.dart', 'ma')!;
      final inside = fuzzyScore('format.dart', 'ma')!;
      final spread = fuzzyScore('my_app.dart', 'ma')!;
      expect(prefix, greaterThan(word));
      expect(word, greaterThan(inside));
      expect(inside, greaterThan(spread));
      expect(fuzzyScore('readme', 'xyz'), isNull);
      expect(fuzzyScore('Fix login issue', 'login'), isNotNull);
    });

    test('ages read like the official menu', () {
      final now = DateTime(2026, 10, 24, 12);
      expect(mentionAge(now.subtract(const Duration(seconds: 20)), now), 'Just now');
      expect(mentionAge(now.subtract(const Duration(minutes: 5)), now), '5 min');
      expect(mentionAge(now.subtract(const Duration(hours: 3)), now), '3 h');
      expect(mentionAge(now.subtract(const Duration(days: 2)), now), '2 days');
      expect(mentionAge(now.subtract(const Duration(days: 70)), now), '2 months');
      expect(mentionAge(now.subtract(const Duration(days: 800)), now), '2 years');
    });
  });

  group('chips edit as one unit', () {
    late MentionTextController c;

    setUp(() {
      c = MentionTextController();
      c.value = const TextEditingValue(text: 'Look at @ma', selection: TextSelection.collapsed(offset: 11));
      c.insertMention('@lib/main.dart', start: 8, end: 11);
    });

    test('picking replaces the @ word with the wire text and a space', () {
      expect(c.text, 'Look at @lib/main.dart ');
      expect(c.selection, const TextSelection.collapsed(offset: 23));
      expect(c.tokens.single.label, 'main.dart');
      expect((c.tokens.single.start, c.tokens.single.end), (8, 22));
    });

    test('backspace at the chip deletes all of it', () {
      // The space first, then the chip in one go.
      c.value = const TextEditingValue(text: 'Look at @lib/main.dart', selection: TextSelection.collapsed(offset: 22));
      expect(c.tokens, hasLength(1));
      c.value = const TextEditingValue(text: 'Look at @lib/main.dar', selection: TextSelection.collapsed(offset: 21));
      expect(c.text, 'Look at ');
      expect(c.selection, const TextSelection.collapsed(offset: 8));
      expect(c.tokens, isEmpty);
    });

    test('the caret never rests inside a chip', () {
      c.selection = const TextSelection.collapsed(offset: 12);
      expect(c.selection.baseOffset, 22);
      // One step left from the end jumps to the start.
      c.selection = const TextSelection.collapsed(offset: 21);
      expect(c.selection.baseOffset, 8);
      // A range grows to whole chips.
      c.selection = const TextSelection(baseOffset: 1, extentOffset: 12);
      expect((c.selection.start, c.selection.end), (1, 22));
    });

    test('typing inside a chip lands after it; text around it shifts it', () {
      c.value = const TextEditingValue(text: 'Look at @lib/mXain.dart ', selection: TextSelection.collapsed(offset: 15));
      expect(c.text, 'Look at @lib/main.dartX ');
      c.value = const TextEditingValue(text: 'Please take a look at @lib/main.dartX ', selection: TextSelection.collapsed(offset: 1));
      expect((c.tokens.single.start, c.tokens.single.end), (22, 36));
    });

    test('a pasted or restored prompt gets its chips', () {
      final restored = MentionTextController();
      restored.text = 'Compare $_login with @"lib/ui/login page.dart"';
      expect([for (final t in restored.tokens) t.label], ['Fix login] issue', 'login page.dart']);
      restored.clear();
      expect(restored.tokens, isEmpty);
    });

    test('typed letters after @ stay text until picked', () {
      final typed = MentionTextController();
      for (final step in ['@', '@l', '@li', '@lib/', '@lib/main.dart']) {
        typed.value = TextEditingValue(
          text: step,
          selection: TextSelection.collapsed(offset: step.length),
        );
      }
      expect(typed.tokens, isEmpty);
    });
  });

  group('in the composer', () {
    Future<MentionTextController> pump(WidgetTester tester) async {
      usePhoneView(tester);
      final controller = MentionTextController();
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Composer(
                    controller: controller,
                    connected: true,
                    running: false,
                    onSend: () {},
                    onStop: () {},
                    leading: AttachButton(onPressed: () {}),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      return controller;
    }

    testWidgets('a chip draws inline and keeps the one-line height', (tester) async {
      final c = await pump(tester);
      final empty = tester.getRect(find.byType(Composer));
      c.value = const TextEditingValue(text: '@', selection: TextSelection.collapsed(offset: 1));
      c.insertMention(_login, start: 0, end: 1);
      await tester.pump();
      expect(find.byType(MentionChip), findsOneWidget);
      expect(find.text('Fix login] issue'), findsOneWidget);
      // The hidden wire text takes no room: one line, same capsule.
      expect(tester.getRect(find.byType(Composer)).height, empty.height);
      final chip = tester.getRect(find.byType(MentionChip));
      final field = tester.getRect(find.byType(TextField));
      expect(chip.height, lessThan(field.height));
      expect(chip.center.dy, moreOrLessEquals(field.center.dy, epsilon: 1.5));
    });

    testWidgets('hardware backspace removes the whole chip', (tester) async {
      final c = await pump(tester);
      await tester.tap(find.byType(TextField));
      await tester.pump();
      c.value = const TextEditingValue(text: 'View @', selection: TextSelection.collapsed(offset: 6));
      c.insertMention('@lib/main.dart', start: 5, end: 6);
      await tester.pump();
      // Delete the trailing space, then the chip.
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(c.text, 'View @lib/main.dart');
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(c.text, 'View ');
      expect(find.byType(MentionChip), findsNothing);
    });
  });

  group('sent bubble', () {
    testWidgets('references draw as chips; credentials keep the mask', (tester) async {
      MentionLabels.add('Fix login] issue');
      await tester.pumpWidget(
        testApp(
          const Scaffold(
            body: Align(
              alignment: Alignment.topRight,
              child: UserBubble(text: 'See what relation @lib/main.dart has to the @Fix login] issue'),
            ),
          ),
        ),
      );
      expect(find.byType(MentionChip), findsNWidgets(2));
      expect(find.text('main.dart'), findsOneWidget);
      expect(find.byType(SecretText), findsNothing);

      await tester.pumpWidget(
        testApp(const Scaffold(body: UserBubble(text: '@lib/main.dart use this sk-0123456789abcdef0123456789abcdef'))),
      );
      expect(find.byType(SecretText), findsOneWidget);
      expect(find.byType(MentionChip), findsNothing);
    });
  });

  for (final brightness in Brightness.values) {
    testWidgets('golden: sent and sending bubbles (${brightness.name})', (tester) async {
      usePhoneView(tester);
      MentionLabels.add('Fix login] issue');
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: Padding(
              padding: const EdgeInsets.fromLTRB(16, 80, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const UserBubble(text: 'See what relation @lib/main.dart has to the @Fix login] issue'),
                  const SizedBox(height: 16),
                  UserBubble(text: 'Go through the pages under @lib/ui/ again against $_login and revise them', pendingLabel: 'Sending'),
                ],
              ),
            ),
          ),
          brightness: brightness,
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/composer_mention_bubble_${brightness.name}.png'),
      );
    });
  }
}
