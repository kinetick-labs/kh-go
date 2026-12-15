// Goldens of the share card itself at its export size (390 logical wide):
// a reply with code / table / maths in every template, a file,
// a plugin (also with its own landing link, too long for
// a QR code), cards with pictures (a prompt's attachments, a
// reply's own, too many for the grid, ones that cannot be had), a
// chat-style long image of several exchanges, and the accent colour.
// Shadows are drawn soft, as the export on a phone draws them.
//
//   flutter test --update-goldens test/share/share_card_golden_test.dart

import 'package:dsh_app/ui/share/qr_code.dart';
import 'package:dsh_app/ui/share/share_card.dart';
import 'package:dsh_app/ui/share/share_content.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:dsh_client/dsh_client.dart' show ImageAttachment;
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const _cardKey = shareCardKey;

void main() {
  for (final template in ShareTemplate.values) {
    softShadowTest('reply card (${template.name})', (tester) async {
      await pumpShareCard(tester, ShareCard(content: sampleReplyContent(), template: template));
      await expectLater(find.byKey(_cardKey), matchesGoldenFile('goldens/card_reply_${template.name}.png'));
    });
  }

  softShadowTest('file card with its first lines', (tester) async {
    await pumpShareCard(
      tester,
      const ShareCard(
        template: ShareTemplate.dark,
        content: ShareContent(
          title: 'Organize sales data',
          blocks: [
            ShareFile(
              name: 'summarize.py',
              typeLabel: 'Text · PY · 2.1 KB',
              description: 'Summarize sales by quarter',
              excerpt: 'import csv\n\ndef quarter(month: int) -> int:\n    return (month - 1) // 3 + 1\n\nwith open("sales.csv") as f:\n    rows = list(csv.DictReader(f))',
              excerptLanguage: 'python',
            ),
          ],
        ),
      ),
    );
    await expectLater(find.byKey(_cardKey), matchesGoldenFile('goldens/card_file_dark.png'));
  });

  softShadowTest('plugin card', (tester) async {
    await pumpShareCard(
      tester,
      const ShareCard(
        content: ShareContent(blocks: [samplePlugin]),
        template: ShareTemplate.card,
      ),
    );
    await expectLater(find.byKey(_cardKey), matchesGoldenFile('goldens/card_plugin_card.png'));
  });

  for (final template in [ShareTemplate.light, ShareTemplate.card]) {
    softShadowTest('plugin card with its own landing link: too long to scan, no QR code (${template.name})', (
      tester,
    ) async {
      await pumpShareCard(
        tester,
        ShareCard(
          content: ShareContent(blocks: const [samplePlugin], link: samplePluginLink()),
          template: template,
        ),
      );
      expect(find.byType(QrCodeView), findsNothing);
      expect(find.text('KH Go on your phone'), findsOneWidget);
      await expectLater(find.byKey(_cardKey), matchesGoldenFile('goldens/card_plugin_link_${template.name}.png'));
    });
  }

  softShadowTest('pictures: the prompt\'s above its bubble, the reply\'s where they stand', (tester) async {
    final p = await photos(tester);
    final answer = [
      'Both are backlit evening shots: the sky is overexposed and the foreground is dark. First look at the adjusted result:',
      dataImage(p[2]),
      'Exposure lowered by 0.7 stops, shadows lifted 30%, color temperature warmed by 300K. The other crops are below too; pick one you like:',
      [dataImage(p[3]), dataImage(p[4]), dataImage(p[5])].join('\n'),
    ].join('\n\n');
    await pumpShareCard(
      tester,
      ShareCard(
        content: ShareContent(
          title: 'Evening photo color grading',
          sessionId: 's1',
          blocks: [
            ShareQuestion(
              'These two shots look a bit gray; help me adjust them',
              images: [
                ShareAttachmentImage(
                  ImageAttachment(attachmentId: 'p0', mediaType: 'image/png', width: 1200, height: 900),
                ),
                ShareAttachmentImage(
                  ImageAttachment(attachmentId: 'p1', mediaType: 'image/png', width: 900, height: 1200),
                ),
              ],
            ),
            ShareAnswer(shareMarkdown(answer, images: true)),
          ],
          model: 'deepseek-v4-pro',
          stats: '1 min 08 sec · 6 steps',
          process: const [
            ShareProcessItem('View file', 2, tool: 'read_image'),
            ShareProcessItem('Run command', 3, tool: 'bash'),
          ],
        ),
      ),
      overrides: [attachmentsFrom(p)],
    );
    await expectLater(find.byKey(_cardKey), matchesGoldenFile('goldens/card_images_light.png'));
  });

  softShadowTest('pictures: more than four leave 「+N」 on the fourth (dark)', (tester) async {
    final p = await photos(tester);
    await pumpShareCard(
      tester,
      ShareCard(
        template: ShareTemplate.dark,
        content: ShareContent(
          title: 'Travel photo selection',
          sessionId: 's1',
          blocks: [
            const ShareQuestion(
              'Pick a few suitable for covers',
              images: [
                ShareAttachmentImage(
                  ImageAttachment(attachmentId: 'p3', mediaType: 'image/png', width: 1000, height: 1000),
                ),
              ],
            ),
            ShareAnswer(shareMarkdown('These compositions are the steadiest:\n\n${[for (final b in p) dataImage(b)].join('\n')}', images: true)),
          ],
          model: 'deepseek-v4-pro',
        ),
      ),
      overrides: [attachmentsFrom(p)],
    );
    expect(find.text('+2'), findsOneWidget);
    await expectLater(find.byKey(_cardKey), matchesGoldenFile('goldens/card_images_grid_dark.png'));
  });

  softShadowTest('pictures that cannot be had are quiet tiles, no words', (tester) async {
    final p = await photos(tester);
    await pumpShareCard(
      tester,
      ShareCard(
        template: ShareTemplate.paper,
        content: ShareContent(
          title: 'Screenshot on remote host',
          sessionId: 's1',
          blocks: [
            const ShareQuestion(
              'What does this error mean?',
              images: [
                ShareAttachmentImage(
                  ImageAttachment(attachmentId: 'gone', mediaType: 'image/png', width: 1080, height: 2340),
                ),
              ],
            ),
            ShareAnswer(
              shareMarkdown(
                'The screenshot shows a permission error:\n\n![](javascript:alert(1))\n\nBoth have expired:\n\n${dataImage(p[0])}\n![](data:image/png;base64,AAAA)',
                images: true,
              ),
            ),
          ],
        ),
      ),
      overrides: [attachmentsFrom(p)],
    );
    for (final word in ['Unable to display', 'Image not found', 'KH Go not connected', 'Tap to retry']) {
      expect(find.textContaining(word), findsNothing);
    }
    await expectLater(find.byKey(_cardKey), matchesGoldenFile('goldens/card_images_missing_paper.png'));
  });

  softShadowTest('several exchanges make a chat-style long image', (tester) async {
    final p = await photos(tester);
    await pumpShareCard(
      tester,
      ShareCard(
        content: ShareContent(
          title: 'Weekend plans for Hangzhou',
          sessionId: 's1',
          blocks: [
            const ShareQuestion('Setting off early Saturday morning; help me plan a one-day route around West Lake.'),
            ShareAnswer(
              shareMarkdown(
                'Follow "North Line → Su Causeway → South Line", avoid the midday crowds:\n\n1. **07:30** Watch the morning mist at Broken Bridge, then walk along Bai Causeway to Solitary Hill\n2. **10:00** Coffee on Beishan Street, take a boat to Three Pools Mirroring the Moon\n3. **13:30** Cycle along Su Causeway, visit Viewing Fish at Flower Harbor\n4. **17:00** Sunset at Leifeng Pagoda',
                images: true,
              ),
            ),
            const ShareQuestion(
              'I took a photo of the broken bridge; help me check the composition',
              images: [
                ShareAttachmentImage(
                  ImageAttachment(attachmentId: 'p0', mediaType: 'image/png', width: 1200, height: 900),
                ),
              ],
            ),
            ShareAnswer(shareMarkdown('The horizon sits on the rule-of-thirds line, very stable. A bit of the branches on the right can be cropped out, making the bridge the sole subject:\n\n${dataImage(p[2])}', images: true)),
            const ShareQuestion('Where is convenient to stay at night?'),
            const ShareAnswer('Staying near **Longxiang Bridge**: direct on Metro Line 1, a ten-minute walk to the lake, and plenty of dinner options in the evening.'),
          ],
          model: 'deepseek-v4-pro',
          stats: '3 min 42 sec · 17 steps',
          process: const [
            ShareProcessItem('Web search', 6, tool: 'web_search'),
            ShareProcessItem('Open webpage', 4, tool: 'web_fetch'),
            ShareProcessItem('Run command', 1, tool: 'bash'),
          ],
        ),
      ),
      overrides: [attachmentsFrom(p)],
    );
    await expectLater(find.byKey(_cardKey), matchesGoldenFile('goldens/card_rounds_light.png'));
  });

  for (final (template, accent) in [(ShareTemplate.card, AppAccent.dusk), (ShareTemplate.glass, AppAccent.turquoise)]) {
    softShadowTest('follows the accent colour (${template.name}, ${accent.id})', (tester) async {
      await pumpShareCard(
        tester,
        ShareCard(content: sampleReplyContent(), template: template),
        accent: accent,
      );
      await expectLater(
        find.byKey(_cardKey),
        matchesGoldenFile('goldens/card_reply_${template.name}_${accent.id}.png'),
      );
    });
  }
}
