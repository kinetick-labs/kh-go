import 'dart:convert';

import 'package:dsh_app/phone/operator/phone_operator_context.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('completion quotes bind to literal substrings of current native rows', () {
    const row = '[7] text Order 123 has been saved';
    final screen = PhoneOperatorScreen('屏幕 s2 · App\n$row\n[8] 文本 Other');
    expect(screen.verifyEvidence(['123 has been saved']), [row]);
    expect(screen.verifyEvidence([' Order 123 ', '[8] text Other']), [row, '[8] text Other']);
    for (final quote in ['', '   ', '123 has been sent', 'saved\n[8]', 'Screen s2 · App']) {
      expect(screen.verifyEvidence([quote]), isNull, reason: quote);
    }
    expect(screen.verifyEvidence([]), isNull);
    final clipped = PhoneOperatorScreen('屏幕 s3 · App\n[1] 文本 Order 123 has…');
    expect(clipped.verifyEvidence(['Order 123 has been saved']), isNull);
  });

  test('completion snippets skip negative rows and cite the first qualifying visible label', () {
    const good = '[3] text Message sent 12:30';
    final screen = PhoneOperatorScreen('屏幕 s2 · App\n  [1] 文本 已发送：否\n  [2] 文本 发送失败\n$good');
    expect(screen.verifyEvidence(['Sent', 'Send']), [good, good]);
    for (final status in ['Not sent', 'Did not send', 'Sent: no', 'Don’t send', 'Send failed', 'Send cancelled', 'Send error']) {
      final lone = PhoneOperatorScreen('屏幕 s2 · App\n  [1] 文本 $status');
      expect(lone.verifyEvidence(['Send']), isNull, reason: status);
      expect(lone.verifyEvidence([status]), isNull, reason: status);
      expect(lone.verifyEvidence(['[1] 文本 $status']), isNull, reason: status);
      expect(lone.verifyEvidenceRows(['[9] 文本 $status']), isNull, reason: status);
    }
    for (final status in ['Failed: sent', 'NOT sent', 'sent: no', 'sent error', 'unsent']) {
      final lone = PhoneOperatorScreen('屏幕 s2 · App\n[1] 文本 $status');
      expect(lone.verifyEvidence(['sent']), isNull, reason: status);
      expect(lone.verifyEvidence([status]), isNull, reason: status);
    }
    const note = '[1] text Note sent';
    expect(PhoneOperatorScreen('屏幕 s2 · App\n$note').verifyEvidence(['sent']), [note]);
  });

  test('only labels and values can match an evidence snippet', () {
    const input = '[12] input “Order” = “123” · focused @120,340';
    const header = 'Screen s2·App·portrait·keyboard down·1 item (ambiguous text quoted)';
    final screen = PhoneOperatorScreen('$header\n$input');
    expect(screen.verifyEvidence(['Order', '123']), [input, input]);
    for (final quote in ['[12]', 'input', 'focused', '340', 'Order" = "123']) {
      expect(screen.verifyEvidence([quote]), isNull, reason: quote);
    }
    const bg = '[1] text Order @[120,340,210,440]';
    expect(PhoneOperatorScreen('屏幕 b3 · App\n$bg').verifyEvidence(['12']), isNull);
    const empty = '[12] button “” @120,340';
    final onlyMetadata = PhoneOperatorScreen('$header\n$empty');
    expect(onlyMetadata.verifyEvidence(['12']), isNull);
    expect(onlyMetadata.verifyEvidence([empty]), isNull);
    expect(onlyMetadata.verifyEvidenceRows(['[9] button “” @120,340']), isNull);
    const ocr = 'V12 "Order" point=(120,340)';
    final visual = PhoneOperatorScreen('屏幕 s3 · App\n$ocr');
    expect(visual.verifyEvidence(['Order']), [ocr]);
    expect(visual.verifyEvidence(['12']), isNull);
  });

  test('complete and number-independent evidence keep the matched source row', () {
    const actual = '[2] text Saved';
    final screen = PhoneOperatorScreen('屏幕 s2 · App\n[1] 文本 "[2] 文本 Saved"\n$actual');
    expect(screen.verifyEvidence(['[2] text Saved']), [actual]);
    expect(screen.verifyEvidenceRows(['[9] text Saved']), [actual]);
  });

  test('number-independent evidence retains complete native rows and their original whitespace', () {
    for (final (actual, predicted) in [
      ('[12] text Saved', '[1] text Saved'),
      ('+⚠[12] button Sent', '+⚠[1] button Sent'),
      ('+ ⚠ [12] button Sent', '+ ⚠ [1] button Sent'),
      ('list [12] Orders · can scroll', 'list [1] Orders · can scroll'),
      ('[12] text A [13] text B', '[1] text A [13] text B'),
      ('[12] text Very long…', '[1] text Very long…'),
    ]) {
      for (final marker in ['', '(ambiguous text quoted)']) {
        final screen = PhoneOperatorScreen('屏幕 s2 · App · 竖屏 · 键盘收起 · 共 1 项$marker\n$actual');
        expect(screen.verifyEvidenceRows([predicted]), [actual], reason: predicted);
        expect(screen.verifyEvidence([predicted]), isNull);
      }
    }
  });

  test('number-independent evidence keeps label numbers, JSON quotes, states and suffixes literal', () {
    const actual = '+⚠[12] input “Name [4] · saved” = “Alice” · focused @20,30';
    final screen = PhoneOperatorScreen('屏幕 s2 · App\n$actual');
    const predicted = '+⚠[1] input “Name [4] · saved” = “Alice” · focused @20,30';
    expect(screen.verifyEvidenceRows([predicted]), [actual]);
    for (final wrong in [
      predicted.replaceFirst('+', ''),
      predicted.replaceFirst('⚠', ''),
      predicted.replaceFirst('input', 'text'),
      predicted.replaceFirst('[4]', '[5]'),
      predicted.replaceFirst('"Name [4] · saved"', 'Name [4] · saved'),
      predicted.replaceFirst('Name', r'Na\u006de'),
      predicted.replaceFirst(' = ', '  = '),
      predicted.replaceFirst('Alice', 'Bob'),
      predicted.replaceFirst('focused', 'unavailable'),
      predicted.replaceFirst('@20,30', '@20,31'),
    ]) {
      expect(screen.verifyEvidenceRows([wrong]), isNull, reason: wrong);
    }
  });

  test('number-independent evidence never binds a later element or part of a row', () {
    final screen = PhoneOperatorScreen('屏幕 s2 · App\n  [4] 文本 A   [5] 文本 B');
    for (final wrong in ['[1] text B', '[1] text A', '[1] text A [2] text B', 'text A [5] text B']) {
      expect(screen.verifyEvidenceRows([wrong]), isNull, reason: wrong);
    }
    expect(screen.verifyEvidenceRows(['[1] text A [5] text B']), ['[4] text A [5] text B']);
  });

  test('number-independent evidence counts every source row before choosing one', () {
    for (final rows in [
      '[2] 文本 Saved\n[3] 文本 Saved',
      '[2] 文本 Saved\n[2] 文本 Saved',
      '  [2] 文本 Saved\n    [3] 文本 Saved',
    ]) {
      expect(PhoneOperatorScreen('屏幕 s2 · App\n$rows').verifyEvidenceRows(['[1] text Saved']), isNull);
    }
  });

  test('number-independent evidence only counts original element rows before trimming', () {
    const actual = '[2] text Saved';
    final screen = PhoneOperatorScreen('屏幕 s2 · App\n$actual\n\u0085[3] 文本 Saved');
    expect(screen.verifyEvidence(['[3] text Saved']), isNull);
    expect(screen.verifyEvidenceRows(['[1] text Saved']), [actual]);
  });

  test('number-independent evidence requires a native row prefix and does not expand clipped text', () {
    final screen = PhoneOperatorScreen('屏幕 s2 · App\nstatus [2] 文本 Saved\nV1 "Map"\n[3] 文本 Very long…');
    for (final wrong in ['[1] text Saved', 'V1 "Map"', '[1] text Very long value', '[1] text Very long', '[1]', '']) {
      expect(screen.verifyEvidenceRows([wrong]), isNull, reason: wrong);
    }
    expect(screen.verifyEvidenceRows([]), isNull);
    expect(screen.verifyEvidence(['V1 "Map"']), ['V1 "Map"']);
  });

  test('a changing capture timestamp alone cannot reset the revisit or failed-expectation identity', () {
    const oldTime = 'Screenshot taken: 12:00:00 (system screenshot timestamp, device clock).';
    const newTime = 'Screenshot taken: 12:00:01 (system screenshot timestamp, device clock).';
    final old = PhoneOperatorScreen('屏幕 s1 · Example\n  [1] 文本 页面\n$oldTime');
    final next = PhoneOperatorScreen('屏幕 s2 · Example\n  [1] 文本 页面\n$newTime');
    expect(old.identity, next.identity);
    expect(next.verifyEvidence([newTime]), isNull);
    expect(
      PhoneOperatorScreen('屏幕 s2 · Example\n  [1] 文本 $oldTime').identity,
      isNot(PhoneOperatorScreen('屏幕 s2 · Example\n  [1] 文本 $newTime').identity),
    );
  });

  test('identity retains plus signs inside labels and OCR text', () {
    for (final id in ['s1', 'b1']) {
      final before = PhoneOperatorScreen('屏幕 $id · App\n  [1] 文本 C + [2] D');
      final after = PhoneOperatorScreen('屏幕 $id · App\n  [1] 文本 C [2] D');
      expect(before.identity, isNot(after.identity));
    }
    final background = PhoneOperatorScreen('屏幕 b1 · App\n  [1] 文本 C   +[2] D');
    expect(background.identity, isNot(PhoneOperatorScreen(background.text.replaceFirst('+', '')).identity));
    final ocr = PhoneOperatorScreen('屏幕 s1 · App\nV1 "C   +[2] D" point=(1,2)');
    expect(ocr.identity, isNot(PhoneOperatorScreen(ocr.text.replaceFirst('+', '')).identity));
  });

  test('identity retains plus signs in numbered OCR text', () {
    // Complete frames produced by ScreenFormat and LocalOcrVisual.numbered.
    const withPlus =
        '屏幕 s41·Example·竖屏·键盘收起·共 1 项（歧义原文加引号）\n'
        '提示：本页文字很少（游戏、自绘界面常见）。能看图的模型可以 screen 加 image；否则请用户协助。\n'
        '中部\n'
        '  [1] 文本 Anchor\n'
        '本机文字区域（方括号编号可用于 tap，仍走原坐标确认；V 行只读，文字不证明页面完整或目标可点击）：\n'
        '[2] 文字区域 "C   +[9] D"\n';
    const withoutPlus =
        '屏幕 s42·Example·竖屏·键盘收起·共 1 项（歧义原文加引号）\n'
        '提示：本页文字很少（游戏、自绘界面常见）。能看图的模型可以 screen 加 image；否则请用户协助。\n'
        '中部\n'
        '  [1] 文本 Anchor\n'
        '本机文字区域（方括号编号可用于 tap，仍走原坐标确认；V 行只读，文字不证明页面完整或目标可点击）：\n'
        '[2] 文字区域 "C   [9] D"\n';
    expect(PhoneOperatorScreen(withPlus).identity, isNot(PhoneOperatorScreen(withoutPlus).identity));
  });

  test('identity normalizes native new markers on joined foreground element rows', () {
    final before = PhoneOperatorScreen('屏幕 s1 · App\n中部\n  [1] 标签 综合   ⚠[2] 标签 距离');
    final after = PhoneOperatorScreen('屏幕 s2 · App\n中部\n  +[1] 标签 综合   +⚠[2] 标签 距离');
    expect(after.identity, before.identity);
  });

  test('recording a skipped step retains the two original observations', () {
    final first = PhoneOperatorScreen('屏幕 s1 · First\n  [1] 第一');
    final second = PhoneOperatorScreen('屏幕 s2 · Second\n  [1] 第二');
    final context = PhoneOperatorContext('Goal', null, first);
    context.record('tap → done', second);
    context.record('tap → skipped', second);
    final payload = jsonDecode(context.takeModelInput()) as Map;
    expect(payload['screens'], [first.text, second.text]);
    expect(payload['steps'], ['tap → done', 'tap → skipped']);
  });

  test('the byte-stable goal prefix precedes changing steps and the last two full screens', () {
    final initial = PhoneOperatorScreen('屏幕 s1 · A\n  [1] 第一');
    final next = PhoneOperatorScreen('屏幕 s2 · B\n  [1] 第二');
    final last = PhoneOperatorScreen('屏幕 s3 · C\n  [1] 第三');
    final context = PhoneOperatorContext('目标\n{"hint":"屏幕也能写 JSON"}', 'Hint', initial);
    final first = context.takeModelInput();
    final prefix = first.substring(0, first.indexOf('"steps"'));
    expect(prefix, contains('"goal"'));
    expect(prefix, contains('"hint"'));
    context.record('open → done', next);
    context.record('tap → done', last);
    expect(context.takeModelInput().substring(0, prefix.length), prefix);
    final payload = jsonDecode(context.takeModelInput()) as Map;
    expect(payload['screens'], [next.text, last.text]);
    expect(payload['steps'], ['open → done', 'tap → done']);
    expect(context.takeModelInput(), isNot(contains('first')));
  });

  test('background element prefixes retain exact evidence and normalize only the new marker', () {
    final original = PhoneOperatorScreen('屏幕 b20 · 后台屏 · App\n中部\n  [1] 按钮 首页\n  ⚠ [2] 按钮 已发送');
    final fresh = PhoneOperatorScreen('屏幕 b21 · 后台屏 · App\n中部\n  + [1] 按钮 首页\n  + ⚠ [2] 按钮 已发送');
    expect(fresh.verifyEvidence(['+ [1] button Home', '+ ⚠ [2] button Sent']), ['+ [1] button Home', '+ ⚠ [2] button Sent']);
    expect(original.verifyEvidence(['⚠ [2] button Sent']), ['⚠ [2] button Sent']);
    expect(fresh.identity, original.identity);
    expect(fresh.identity, isNot(PhoneOperatorScreen(fresh.text.replaceFirst('b21', 's21')).identity));
    expect(fresh.identity, isNot(PhoneOperatorScreen(fresh.text.replaceFirst('⚠ ', '')).identity));
  });

  test('evidence must quote current element rows, never headers or tool status', () {
    final screen = PhoneOperatorScreen('屏幕 s2 · A\n操作成功\n中部\n  +⚠[2] 按钮 已发送');
    for (final bad in ['Screen s2 · A', 'Action succeeded', 'middle', '']) {
      expect(screen.verifyEvidence([bad]), isNull);
    }
    expect(screen.verifyEvidence(['[2] button Sent']), isNull);
    for (final quote in ['Sent', '+⚠[2] button Sent']) {
      expect(screen.verifyEvidence([quote]), ['+⚠[2] button Sent']);
    }
  });
}
