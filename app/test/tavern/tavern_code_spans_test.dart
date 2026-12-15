import 'package:dsh_app/tavern/tavern_canvas.dart';
import 'package:dsh_app/tavern/tavern_code_spans.dart';
import 'package:dsh_app/tavern/tavern_components.dart';
import 'package:dsh_app/tavern/tavern_islands.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:html/parser.dart' as html;

void main() {
  test('HTML examples stay in native Markdown and in a canvas code node', () {
    for (final (input, text) in [
      ('Note `<div>plants</div>` end', '<div>plants</div>'),
      ('Note `` before ` <div>plants</div> ` after `` end', 'before ` <div>plants</div> ` after'),
      ('Note `` before `\n<html><body>plants</body></html>\n` after `` end', 'before ` <html><body>plants</body></html> ` after'),
      ('Note `` <dsh-item name=’plants’>branches and leaves</dsh-item> `` end', '<dsh-item name=’plants’>branches and leaves</dsh-item>'),
      ('Note `` <div title=’`’>plants</div> `` end', '<div title=’`’>plants</div>'),
    ]) {
      expect((tavernParts(input).single as TavernTextPart).markdown, input);
      for (final streaming in [false, true]) {
        final rendered = html.parseFragment(tavernStoryHtml(input, streaming: streaming));
        expect(rendered.querySelector('code')?.text, text);
        expect(rendered.querySelectorAll('template, div, dsh-item'), isEmpty);
        expect(rendered.text, 'Note $text end');
      }
    }
  });

  test('real component and HTML neighbours survive code examples', () {
    const component = '<dsh-item name=’branch’>leaf</dsh-item>';
    expect(tavernParts('Example `` $component ``; $component').map((p) => p.runtimeType), [
      TavernTextPart,
      TavernComponentPart,
    ]);
    const sample = 'Note `` before ` <div>text</div> ` after ``';
    final island = tavernParts('$sample\n\n<div>actual page</div>').single as TavernIslandPart;
    final doc = html.parseFragment(island.html);
    expect(doc.querySelector('code')?.text, 'before ` <div>text</div> ` after');
    expect(doc.querySelectorAll('div').map((e) => e.text), ['actual page']);
    const raw = '<html><body>actual page</body></html>';
    final canvas = html.parseFragment(tavernStoryHtml('$sample\n\n$raw'));
    expect(canvas.querySelector('code')?.text, 'before ` <div>text</div> ` after');
    expect(canvas.querySelectorAll('template'), hasLength(1));
    expect(canvas.querySelector('template')?.text, raw);
  });

  test('unmatched runs and backticks in HTML attributes cannot claim a real card', () {
    for (final prefix in ['Note `` unclosed `', '<i title=’`’>mark</i>', 'Note `\n\n']) {
      final tail = prefix.startsWith('<i') ? 'end `' : 'end';
      final page = html.parseFragment(tavernStoryHtml('$prefix\n<html><body>panel</body></html>\n$tail'));
      expect(page.querySelectorAll('template'), hasLength(1), reason: prefix);
    }
  });

  test('custom tag names cannot swallow later Markdown examples', () {
    const example = '`<div>sample</div>`';
    const front = '<html><body>actual page</body></html>';
    for (final name in ['pre-card', 'style-demo', 'title:card', 'iframe.part', 'script1']) {
      final prose = '<$name>before</$name> after $example end';
      final span = tavernCodeSpans(prose).single;
      expect(prose.substring(span.start, span.end), example);
      final live = html.parseFragment(tavernStoryHtml(prose, streaming: true));
      expect(live.querySelector('code')?.text, '<div>sample</div>');
      final settled = html.parseFragment(tavernStoryHtml('$prose\n\n$front'));
      expect(settled.querySelector('code')?.text, '<div>sample</div>');
      expect(settled.querySelector('template')?.text, front);
    }
  });

  test('examples between real HTML elements in a raw paragraph are still prose', () {
    const card = '<div data-sample=’`code`’>author `keep` <div>inner</div></div>';
    for (final name in ['hello-card', 'pre-card', 'div']) {
      final input = '<$name>Note</$name> example `<div>sample</div>` $card';
      final island = tavernParts(input).single as TavernIslandPart;
      for (final rendered in [island.html, tavernStoryHtml(input)]) {
        final doc = html.parseFragment(rendered);
        expect(doc.querySelector('code')?.text, '<div>sample</div>');
        expect(doc.querySelectorAll('code'), hasLength(1));
        expect(rendered, contains(card));
      }
    }
  });

  test('an unmatched tick in a preceding real card cannot take the example after it', () {
    const front = '<html><body>inside real card `</body></html>';
    const line = 'Note `<div>sample</div>`.';
    const second = '<html><body>second page</body></html>';
    for (final streaming in [false, true]) {
      final rendered = html.parseFragment(tavernStoryHtml('$front\n$line\n$second', streaming: streaming));
      expect(rendered.querySelector('code')?.text, '<div>sample</div>');
      expect(rendered.querySelectorAll('template').map((e) => e.text), streaming ? isEmpty : [front, second]);
    }
  });

  test('a real document cannot consume a later inline component example', () {
    const example = '`<dsh-item>sample</dsh-item>`';
    for (final tag in ['html', 'head', 'body']) {
      final front = '<$tag>inside real card `</$tag>${tag == 'head' ? '<body>body text</body>' : ''}';
      final text = '$front\nExample $example.\n<dsh-item>real</dsh-item>';
      final prepared = tavernComponentTagsOut(text);
      expect(prepared, '$front\nExample $example.\nreal');
      expect(tavernSplitComponents(text).whereType<TavernComponent>().map((p) => p.body), ['real']);
      final live = html.parseFragment(tavernStoryHtml(prepared, streaming: true));
      expect(live.querySelector('code')?.text, '<dsh-item>sample</dsh-item>');
    }
  });

  test('a long unfinished tag name still leaves visible prose code', () {
    final input = '<${'x'* (100 * 1024)} `grass`';
    final span = tavernCodeSpans(input).single;
    expect(input.substring(span.start, span.end), '`grass`');
  });

  test('draft and visual novel preparation preserve component examples', () {
    const example = '`` <dsh-item name=’leaf’>branch</dsh-item> ``';
    const input = 'Example $example real <dsh-item>outside</dsh-item> end<dsh-';
    final prepared = tavernComponentTagsOut(input);
    expect(prepared, 'Example $example real outside end');
    final live = html.parseFragment(tavernStoryHtml(prepared, streaming: true));
    expect(live.querySelector('code')?.text, '<dsh-item name=’leaf’>branch</dsh-item>');
    expect(live.querySelector('dsh-item'), isNull);
    expect(live.text, 'Example <dsh-item name=’leaf’>branch</dsh-item> real outside end');
  });
  test('a card owns its internal backticks and an example can wrap the whole card', () {
    for (final internal in ['<script>let x = `text`;</script>', '<i title=’`’>body</i>', 'body only `', '<em>body</em>`name` following']) {
      final front = '<html><body>card $internal</body></html>';
      final ordinary = 'delimiter `.\n$front\nend.';
      final settled = html.parseFragment(tavernStoryHtml(ordinary));
      expect(settled.querySelector('template')?.text, front);
      expect(settled.querySelector('code'), isNull);
      final draft = html.parseFragment(tavernStoryHtml(ordinary, streaming: true));
      expect(draft.text, contains('delimiter `.'));
      expect(draft.text, isNot(contains('card')));
      for (final streaming in [false, true]) {
        final quoted = html.parseFragment(tavernStoryHtml('Example `$front` done.', streaming: streaming));
        expect(quoted.querySelector('code')?.text, front);
        expect(quoted.querySelector('template'), isNull);
      }
    }
  });

  test('real components, fenced samples and later inline marks retain their boundaries', () {
    const real = '<dsh-item name=’Key’>key</dsh-item>';
    const sample = '<dsh-item>example</dsh-item>';
    for (final fence in ['~~~', '```', '~~~~']) {
      final fenced = '${fence}text\n` $sample\n$fence';
      final input = '$fenced\n$real\nExample `name`';
      expect(tavernParts(input).whereType<TavernComponentPart>().map((p) => p.component.body), ['key']);
      expect(tavernComponentTagsOut(input), '$fenced\nkey\nExample `name`');
    }
  });

  test('the body of one real component cannot claim its next sibling', () {
    const real = '<dsh-item name=’Key’>key</dsh-item>';
    const withTick = '<dsh-item>A `</dsh-item> <dsh-item>B</dsh-item> tail `';
    expect(tavernSplitComponents(withTick).whereType<TavernComponent>().map((p) => p.body), ['A `', 'B']);
    expect(tavernComponentTagsOut(withTick), 'A ` B tail `');
    expect(tavernComponentTagsOut('Example `$real` real $real'), 'Example `$real` real key');
  });
  test('fence-like lines inside a real card cannot consume prose or its next fence', () {
    const real = '<dsh-item>obtained</dsh-item>';
    const literal = '<dsh-item>example</dsh-item>';
    for (final tag in ['html', 'div', 'pre', 'script', 'hello-card']) {
      for (final mark in ['~~~', '```']) {
        final front = '<$tag>author words\n$mark\n</$tag>';
        final fenced = '${mark}text\n$literal\n$mark';
        final input = '$front\n$real\n$fenced\n$real';
        expect(tavernSplitComponents(input).whereType<TavernComponent>().map((p) => p.body), ['obtained', 'obtained']);
        expect(tavernComponentTagsOut(input), '$front\nobtained\n$fenced\nobtained');
        expect(tavernParts(input).whereType<TavernComponentPart>().map((p) => p.component.body), ['obtained', 'obtained']);
      }
    }
  });
  test('separately cited opening and closing tags leave the components between them live', () {
    const real = '<dsh-item>real item</dsh-item>';
    for (final mark in ['`', '``']) {
      for (final (opening, closing) in [
        ('<dsh-item>', '</dsh-item>'),
        ('write <dsh-item> tag', 'ends at </dsh-item> here'),
        ('<dsh-item><em>', '</em></dsh-item>'),
        ('<dsh-item><strong>x</strong>', '</dsh-item>'),
        ('<dsh-item><i/>', '</dsh-item>'),
      ]) {
        final before = 'Example $mark$opening$mark, middle ';
        final after = ', end $mark$closing$mark';
        for (final prefix in ['', '<html><body>solo `</body></html>\n']) {
          final input = '$prefix$before$real$after';
          expect(tavernSplitComponents(input).whereType<TavernComponent>().map((p) => p.body), ['real item']);
          expect(tavernComponentTagsOut(input), '$prefix${before}real item$after');
        }
      }
    }
  });

  test('tags in separate inline examples cannot hide an ordinary prose fence', () {
    for (final name in ['section', 'pre', 'hello-card']) {
      for (final mark in ['~~~', '```']) {
        final before = 'Open `<$name>`.';
        final after = 'Close `</$name>`.';
        final fence = '${mark}text\n<div>example</div>\n$mark';
        final input = '$before\n\n$fence\n\n$after';
        expect(tavernProseFences(input).map((m) => m[0]), [fence]);
        expect((tavernParts(input).single as TavernTextPart).markdown, input);
        final mixed = tavernParts('$input\n\n<div>real</div>').single as TavernIslandPart;
        final rendered = html.parseFragment(mixed.html);
        expect(rendered.querySelectorAll('div').map((d) => d.text), ['real']);
        expect(rendered.querySelector('pre code')?.text, '<div>example</div>');
      }
    }
  });

  test('separate quoted section tags leave the fence and its following component intact', () {
    const fence = '~~~text\n<div>example</div>\n~~~';
    for (final ticks in ['`', '``']) {
      final example = 'Open $ticks<section>$ticks.\n\n$fence\n\nClose $ticks</section>$ticks.';
      for (final streaming in [false, true]) {
        expect(tavernProseFences(example, streaming: streaming).map((match) => match[0]), [fence]);
        final rendered = html.parseFragment(tavernStoryHtml(example, streaming: streaming));
        expect(rendered.querySelector('pre code')?.text, '<div>example</div>');
        expect(rendered.querySelectorAll('div, section'), isEmpty);
      }
      expect((tavernParts(example).single as TavernTextPart).markdown, example);
      final pieces = tavernSplitComponents('$example\n<dsh-item>real object</dsh-item>');
      expect(pieces.whereType<TavernComponent>().map((component) => component.body), ['real object']);
      expect(tavernComponentTagsOut('$example\n<dsh-item>real object</dsh-item>'), '$example\nreal object');
    }
  });

  test('backticks in a preserved block leave a later document visible', () {
    const front = '<html><body>real</body></html>';
    for (final tag in ['div', 'section', 'panel-card']) {
      for (final ticks in ['`', '``']) {
        final input = '<$tag>author $ticks</$tag>\n$front\nend $ticks';
        final rendered = html.parseFragment(tavernStoryHtml(input));
        expect(rendered.querySelectorAll('template').map((e) => e.text), [front]);
        expect(rendered.querySelector(tag)?.text, 'author $ticks');
      }
    }
  });

  test('two real prose spans do not make the HTML between them a citation', () {
    for (final ticks in ['`', '``']) {
      final raw = '<div>raw ${ticks}x$ticks tail</div>';
      final input = '${ticks}a$ticks prose $raw prose ${ticks}b$ticks';
      final rendered = html.parseFragment(tavernStoryHtml(input));
      expect(rendered.querySelectorAll('code').map((e) => e.text), ['a', 'b']);
      expect(rendered.querySelector('div')?.outerHtml, raw);
    }
  });
}
