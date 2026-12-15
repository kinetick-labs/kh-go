import 'package:dsh_app/ui/chat/render/stream_repair.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (name, source, expected) in [
    ('closed target before emphasis', 'before[link](x) **after', 'before[link](x) **after**'),
    ('newline before a later parenthesis', 'before[link](x\nlater)', 'before[link](#)'),
    ('newline without a later parenthesis', 'Before[link](x\nAfter', 'Before[link](#)'),
    ('unfinished image before newline', 'before![image](x\nlater)', 'before'),
    ('closed image before newline', 'Before![image](x)\n**After', 'Before![image](x)\n**After**'),
    ('empty closed target', '[label]() **After', '[label]() **After**'),
    ('only the final target is incomplete', '[a](1)[b](2)[c](3', '[a](1)[b](2)[c](#)'),
    ('CRLF target boundary', '[label](x\r\n)', '[label](#)'),
    ('Unicode separator keeps the existing target rule', '[text](x\u2028y) **after', '[text](x\u2028y) **after**'),
    ('bare carriage return keeps the existing target rule', '[text](x\ry) **After', '[text](x\ry) **After**'),
  ]) {
    test(name, () {
      expect(repairStreamingMarkdown(source), expected);
      final repair = StreamingMarkdownRepair();
      for (var end = 0; end <= source.length; end++) {
        final prefix = source.substring(0, end);
        expect(repair.repair(prefix), repairStreamingMarkdown(prefix));
      }
      expect(repair.repair(source), expected);
    });
  }
}
