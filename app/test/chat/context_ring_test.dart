// The context's ring on the composer's ＋ key (no room of its own, the two
// end keys still match), and 接着说 in the send menu.

import 'package:kh_app/state/chat_state.dart' show SendMode;
import 'package:kh_app/ui/chat/composer.dart';
import 'package:kh_app/ui/chat/widgets/attachments.dart';
import 'package:kh_app/ui/chat/widgets/context_ring.dart';
import 'package:kh_app/ui/chat/widgets/send_mode.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

void main() {
  setUpAll(loadTestFonts);

  testWidgets('the ring takes no room and is read out with the key', (tester) async {
    usePhoneView(tester);
    final semantics = tester.ensureSemantics();
    Widget composer(double? fraction) => testApp(
      Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: Composer(
            controller: TextEditingController(),
            connected: true,
            running: false,
            onSend: () {},
            onStop: () {},
            leading: AttachButton(onPressed: () {}, contextFraction: fraction),
          ),
        ),
      ),
    );
    await tester.pumpWidget(composer(null));
    await tester.pumpAndSettle();
    final field = tester.getRect(find.byType(TextField));
    await tester.pumpWidget(composer(0.34));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(TextField)), field);
    expect(tester.getSize(find.byType(ContextRing)), const Size(36, 36));
    expect(tester.getSemantics(find.bySemanticsLabel(RegExp('^Add image or file'))).value, 'Context 34% used');
    semantics.dispose();
  });

  testWidgets('the send menu also offers to keep talking', (tester) async {
    usePhoneView(tester);
    final picked = <String>[];
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: SendModeToolbar(
            onPick: (mode) => picked.add(mode.name),
            modes: const {SendMode.queue},
            onDictate: () => picked.add('dictate'),
          ),
        ),
      ),
    );
    expect(find.text('Steer'), findsNothing);
    await tester.tap(find.text('Queue'));
    await tester.tap(find.text('Keep talking'));
    expect(picked, ['queue', 'dictate']);
  });
}
