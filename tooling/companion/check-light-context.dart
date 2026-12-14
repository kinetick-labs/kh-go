// Run with App package configuration, or a Dart-only package config containing
// http ^1.6.0. Imports the actual light history/SSE implementation, no Flutter.
import 'dart:convert';
import 'dart:io';

import 'package:http/testing.dart';
import 'package:http/http.dart' as http;

import '../../app/lib/companion/companion_context.dart';
import '../../app/lib/companion/companion_light.dart';

void check(bool value, String message) {
  if (!value) throw StateError(message);
}

void equal(Object? actual, Object? expected) =>
    check(jsonEncode(actual) == jsonEncode(expected), '$actual != $expected');

Future<void> main() async {
  final root = await Directory.systemTemp.createTemp('companion-context-check-');
  final file = File('${root.path}/light-chat.json');
  try {
    const raw = 'Hello,  this is the user's original wording.';
    const legacy = '〔Nov 8, Sunday 13:20, patted your head〕\n$raw';
    await file.writeAsString(
      jsonEncode({
        'v': 1,
        'lines': [
          {'role': 'user', 'text': legacy},
          {'role': 'assistant', 'text': 'Hello there'},
          {'role': 'user', 'text': '〔Narration entered by the user〕\nKeep'},
        ],
      }),
    );
    final history = CompanionLightHistory(file);
    await history.load();
    equal(history.lines.first.text, raw);
    equal(history.lines.first.legacyText, legacy);
    equal(history.lines.last.text, '〔Narration entered by the user〕\nKeep');
    await history.save();
    final saved = jsonDecode(await file.readAsString()) as Map;
    equal(saved['v'], 2);
    equal((saved['lines'] as List).first['legacyText'], legacy);
    final reread = CompanionLightHistory(file);
    await reread.load();
    equal(reread.lines.map((e) => e.toJson()).toList(), history.lines.map((e) => e.toJson()).toList());
    print('PASS v1 migration persists a lossless backup and v2 round-trips verbatim');

    final now = DateTime.utc(2026, 11, 8, 5, 20);
    final context = companionTurnContext(
      now: now,
      utcOffsetMinutes: 480,
      events: [CompanionContextEvent(id: 'e1', kind: 'pet', at: now, detail: 'Head Pat')],
    );
    Map<String, Object?>? sent;
    final client = MockClient.streaming((request, body) async {
      sent = jsonDecode(await body.bytesToString()) as Map<String, Object?>;
      return http.StreamedResponse(
        Stream.value(
          utf8.encode(
            data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"Received"}}\n\n
            'data: {"type":"message_stop"}\n\n',
          ),
        ),
        200,
      );
    });
    try {
      final before = await file.readAsString();
      final words = await streamCompanionReply(
        client: client,
        apiKey: 'synthetic-not-a-key',
        system: 'Fixed system',
        lines: reread.context(),
        context: context,
      ).toList();
      equal(words, ['Received']);
      equal(await file.readAsString(), before);
      final messages = sent!['messages'] as List;
      equal(sent!['system'], 'Fixed system');
      check(messages.every((m) => m['role'] == 'user' || m['role'] == 'assistant'), 'messages-level system');
      final content = messages.last['content'] as List;
      equal(content.first['text'], '〔Narration entered by the user〕\nKeep');
      check((content[1]['text'] as String).contains('Head Pat'), 'request event missing');
      check(!before.contains('<companion_context>'), 'event persisted as human text');
      check(!jsonEncode(sent).contains('legacyText'), 'migration backup was sent to model');
      print('PASS actual SSE request has top-level system and transient event block; disk stays unchanged');
    } finally {
      client.close();
    }

    await reread.clear();
    const literal = '〔Nov 8, Sunday 13:20〕\nThe user deliberately entered this date';
    reread.add(const CompanionLine.user(literal));
    await reread.save();
    final finalRead = CompanionLightHistory(file);
    await finalRead.load();
    equal(finalRead.lines.single.text, literal);
    equal(finalRead.lines.single.legacyText, null);
    print('PASS v2 user-written date-shaped text is never stripped');
    final window = CompanionLightHistory(File('${root.path}/window.json'));
    var oldMetadataUnits = 0;
    final totals = <String, int>{};
    for (var turn = 1; turn <= 100; turn++) {
      window.add(CompanionLine.user('Original quote $turn'));
      final humans = window.context().where((e) => !e.fromHer).length;
      equal(humans, turn < 12 ? turn : 12);
      oldMetadataUnits += humans;
      if ([10, 50, 100].contains(turn)) totals['$turn'] = oldMetadataUnits * 60;
      window.add(CompanionLine.her('Answer $turn'));
    }
    equal(totals, {'10': 3300, '50': 32040, '100': 68040});
    print('PASS actual 24-line window verifies metadata estimate at 10/50/100 turns: $totals');
    print(jsonEncode({'passed': 4, 'failed': 0, 'scope': 'actual Dart files and mocked HTTP; no real API or Flutter'}));
  } finally {
    await root.delete(recursive: true);
  }
}
