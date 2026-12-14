import 'package:dsh_app/tavern/tavern_live2d.dart';
import 'package:dsh_app/tavern/tavern_markers.dart';
import 'package:dsh_app/tavern/tavern_preview.dart';
import 'package:dsh_app/tavern/tavern_provider.dart';
import 'package:dsh_app/tavern/tavern_sprites.dart';
import 'package:dsh_app/tavern/tavern_storybook.dart';
import 'package:dsh_app/ui/chat/render/markdown_body.dart';
import 'package:dsh_app/ui/tavern/tavern_chat_page.dart';
import 'package:dsh_app/ui/tavern/tavern_vn_view.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:dsh_tavern/dsh_tavern.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';

TavernMessage _her(String text) =>
    TavernMessage(nodeId: 'n', role: TavernRole.character, speaker: 'Lin Wan', text: text, at: DateTime(2026));

void main() {
  test('a marker is read in its usual spellings and never shown', () {
    expect(tavernMarkerIn('[emotion:happy]She smiled.'), 'Happy');
    expect(tavernMarkerIn('She smiled. [emotion:shy]'), 'Shy');
    expect(tavernMarkerIn('[Expression: joy] She smiles.'), 'joy');
    expect(tavernMarkerIn('[emotion: sad]'), 'sad');
    expect(tavernMarkerIn('[Emotion: Surprised ]'), 'Surprised');
    expect(tavernMarkerIn('She looks at [the map] and says.'), isNull);
    expect(tavernMarkerIn('[Emoji:]'), isNull);

    expect(tavernStripMarkers('[emotion:happy]She smiled.'), 'She smiled.');
    expect(tavernStripMarkers('She smiled. [expression: happy]\n"Come on."'), 'She smiled.\n"Come on."');
    // A line that was only a marker goes; the paragraphs keep their gap.
    expect(tavernStripMarkers('She pushes the door open.\n\n[expression:surprised]\n\n"Who?"'), 'She pushed the door open.\n\n"Who?"');
    const plain = 'She looked at [the map] and said.\n\nNext paragraph';
    expect(identical(tavernStripMarkers(plain), plain), isTrue);
    expect(tavernStoryParagraphs('[Expression: happy] She smiled.\n[Expression: sad]'), ['She smiled.']);
  });

  test("Visual novel's pages carry the marker in force, without its words", () {
    final pages = tavernPages([_her('[expression:happy] She smiles and hands over tea.\n\nShe lowers her head again.\n\n[expression:sad]\nTears fall.')]);
    expect(pages.map((p) => p.text), ['She smiled and handed over the tea.', 'She lowered her head again.', 'Tears fell.']);
    expect(pages.map((p) => p.marker), ['Happy', 'Happy', 'Sad']);
    // A marker only at the end: the whole message's.
    final trailing = tavernPages([_her('She pushes the door open.\n\n"Who?"\n\n[expression:surprised]')]);
    expect(trailing.map((p) => (p.text, p.marker)), [('She pushes the door open.', 'Surprised'), ('"Who?"', 'Surprised')]);
    expect(tavernPages([_her('She pushes the door open.')]).single.marker, isNull);
  });

  test('a marker picks the sprite and the Live2D feeling before the words do', () {
    const sprites = {'joy': '/joy.png', 'sadness': '/sad.png', 'Surprised': '/surprised.png', 'neutral': '/neutral.png'};
    expect(tavernSpriteFor(sprites, 'She smiled.', marker: 'Surprised'), '/surprised.png'); // by name
    expect(tavernSpriteFor(sprites, 'She lowers her head.', marker: 'Happy'), '/joy.png'); // by the feeling it names
    expect(tavernSpriteFor(sprites, 'She cried.', marker: '???'), '/sad.png'); // unknown: the words decide
    expect(tavernSpriteFor(sprites, 'She lowers her head.'), '/neutral.png');

    String? emotion({String? marker, required String text}) => tavernStageCues(
      you: false,
      text: text,
      marker: marker,
    ).where((c) => c.$1 == 'emotion').map((c) => c.$2['name'] as String).firstOrNull;
    expect(emotion(marker: 'shy', text: 'She smiled.'), 'shy');
    expect(emotion(marker: 'Sad', text: 'She smiled.'), 'sad');
    expect(emotion(text: 'She smiled.'), 'happy');
    expect(emotion(text: 'She pushes the door open.'), isNull);
  });

  testWidgets('in the transcript a marker is not a word', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final tavern = PreviewTavern(tick: Duration.zero);
    final chat = (await tester.runAsync(() => tavern.createChat('sample-innkeeper')))!;
    await tester.runAsync(() => tavern.narrate(chat, '[Emotion: happy] She smiled and handed over a cup of tea.'));
    tester.view.physicalSize = const Size(390, 844) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [tavernProvider.overrideWith((ref) => tavern)],
        child: MaterialApp(
          theme: withTestFonts(buildLightTheme()),
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: TavernChatPage(chatId: chat),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final bodies = tester.widgetList<MarkdownBody>(find.byType(MarkdownBody)).map((b) => b.text);
    expect(bodies, contains('She smiles and hands over a cup of tea.'));
    expect(bodies.where((t) => t.contains('[emoji')), isEmpty);
  });
}
