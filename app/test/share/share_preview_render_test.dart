// Not a check: renders every card the goldens cover at the export's 3× into
// $SHARE_PREVIEW_DIR (for side-by-side review). Skipped unless it is set.
//
//   SHARE_PREVIEW_DIR=/path flutter test test/share/share_preview_render_test.dart

import 'dart:io';
import 'dart:ui' as ui;

import 'package:dsh_app/ui/share/share_card.dart';
import 'package:dsh_app/ui/share/share_content.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:dsh_client/dsh_client.dart' show ImageAttachment;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

final _dir = Platform.environment['SHARE_PREVIEW_DIR'];

Future<void> _save(WidgetTester tester, String name) async {
  {
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(shareCardKey));
    final bytes = await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return data!.buffer.asUint8List();
    });
    await tester.runAsync(() => File('$_dir/$name.png').writeAsBytes(bytes!));
  }
}

void _preview(String name, Future<void> Function(WidgetTester tester) body) =>
    softShadowTest(name, body, skip: _dir == null);

void main() {
  for (final template in ShareTemplate.values) {
    _preview('reply ${template.name}', (tester) async {
      await pumpShareCard(tester, ShareCard(content: sampleReplyContent(), template: template));
      await _save(tester, 'after_reply_${template.name}');
    });
  }

  for (final (template, accent) in [
    (ShareTemplate.light, AppAccent.amber),
    (ShareTemplate.card, AppAccent.dusk),
    (ShareTemplate.glass, AppAccent.turquoise),
    (ShareTemplate.paper, AppAccent.daiqing),
  ]) {
    _preview('accent ${template.name} ${accent.id}', (tester) async {
      await pumpShareCard(
        tester,
        ShareCard(content: sampleReplyContent(), template: template),
        accent: accent,
      );
      await _save(tester, 'after_accent_${template.name}_${accent.id}');
    });
  }

  _preview('pictures', (tester) async {
    final p = await photos(tester);
    final answer = [
      'Both are backlit evening shots: the sky is overexposed and the foreground is dark. First look at the adjusted result:',
      dataImage(p[2]),
      'Exposure lowered by 0.7 stops, shadows lifted 30%, color temperature warmed by 300K. The other crops are below too; pick one you like:',
      [dataImage(p[3]), dataImage(p[4]), dataImage(p[5])].join('\n'),
    ].join('\n\n');
    for (final template in ShareTemplate.values) {
      await pumpShareCard(
        tester,
        ShareCard(
          template: template,
          content: ShareContent(
            title: 'Evening photo color grading',
            sessionId: 's1',
            blocks: [
              const ShareQuestion(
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
              ShareProcessItem('Run command', 3, tool: 'bash'),
              ShareProcessItem('View file', 2, tool: 'read_image'),
            ],
          ),
        ),
        overrides: [attachmentsFrom(p)],
      );
      await _save(tester, 'after_images_${template.name}');
    }
  });

  _preview('grid', (tester) async {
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
    await _save(tester, 'after_images_grid_dark');
  });

  _preview('rounds', (tester) async {
    final p = await photos(tester);
    for (final template in [ShareTemplate.light, ShareTemplate.paper]) {
      await pumpShareCard(
        tester,
        ShareCard(
          template: template,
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
      await _save(tester, 'after_rounds_${template.name}');
    }
  });

  _preview('long and plugin', (tester) async {
    await pumpShareCard(tester, ShareCard(content: sampleLongContent()));
    await _save(tester, 'after_long_light');
    await pumpShareCard(
      tester,
      const ShareCard(
        content: ShareContent(blocks: [samplePlugin]),
        template: ShareTemplate.card,
      ),
    );
    await _save(tester, 'after_plugin_card');
  });
}
