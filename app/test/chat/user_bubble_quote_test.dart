// 长按自己发的消息可以「引用」，只引正文；引用条和气泡一样遮住密钥。

import 'package:kh_app/ui/chat/widgets/quote_chip.dart';
import 'package:kh_app/ui/chat/widgets/user_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

const _sk = 'sk-4c1f0e7b9a2d4e6f8a1b3c5d7e9fa3f9';

void main() {
  testWidgets('quoting your own message quotes its words, not the quote it opened with', (tester) async {
    usePhoneView(tester);
    final quoted = <String>[];
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Center(
            child: UserBubble(text: '> 旧的引文\n\n我的问题', onQuote: quoted.add),
          ),
        ),
      ),
    );
    final paragraph = tester.renderObject<RenderParagraph>(
      find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText() == '我的问题'),
    );
    final word = TextSelection(baseOffset: 0, extentOffset: '我的问题'.length);
    final box = paragraph.getBoxesForSelection(word).single.toRect();
    final gesture = await tester.startGesture(paragraph.localToGlobal(box.topLeft + const Offset(2, 2)));
    for (var frame = 0; frame < 40; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.moveTo(paragraph.localToGlobal(box.bottomRight - const Offset(2, 2)));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextSelectionToolbarTextButton, 'Quote'));
    await tester.pumpAndSettle();
    expect(quoted, ['我的问题']);
  });

  testWidgets('the quote chip masks a credential', (tester) async {
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Center(
            child: QuoteChip(quote: 'key $_sk', onRemove: () {}),
          ),
        ),
      ),
    );
    expect(find.textContaining(_sk), findsNothing);
  });
}
