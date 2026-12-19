// A community.json with every kind of entry, a matching market index and a
// scripted HTTP fake for the Community tests.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dsh_app/update/update_http.dart';

/// Everything filled in (example values, not the shipped ones).
String sampleFeed({int revision = 7, String tagline = 'Open-source project; stars welcome'}) => jsonEncode({
  'schema': 1,
  'revision': revision,
  'updatedAt': '2026-10-24T00:00:00Z',
  'tagline': tagline,
  'plugins': [
    {'name': 'novel-writer', 'note': 'Five sub-agents write a long piece together'},
    {'name': 'dsh-approval-gate', 'note': 'Ask before dangerous commands'},
    {'name': 'not-in-the-index'},
  ],
  'prompts': [
    {'title': 'Compile weekly report', 'summary': 'Write a weekly report based on commit records', 'icon': 'doc', 'prompt': 'Look at the Git commits from the past week and put together a weekly report.'},
    {'title': 'Understand errors', 'summary': 'Cause, fix, and verification', 'icon': 'bug', 'prompt': 'Help me explain this error:\n\n'},
    {'title': 'Make data into charts', 'summary': 'Table, totals, and one chart', 'icon': 'chart', 'prompt': 'Turn data into a chart.'},
    {'title': 'Learn a language in two weeks', 'summary': 'Daily plans and exercises', 'icon': 'school', 'prompt': 'Learn Rust in two weeks.'},
  ],
  'groups': [
    {
      'kind': 'qq',
      'title': 'QQ group',
      'subtitle': 'Group number 123456789',
      'url': 'https://qm.qq.com/q/example',
      'copy': '123456789',
    },
    {'kind': 'wechat', 'title': 'WeChat Official Account', 'subtitle': 'Search "dsh-go"', 'qr': 'https://example.com/wechat'},
    {'kind': 'telegram', 'title': 'Telegram', 'subtitle': 't.me/example', 'url': 'https://t.me/example'},
    {'kind': 'qq', 'title': 'Unfilled group', 'url': '', 'qr': '', 'copy': ''},
    {'kind': 'forum', 'title': 'Unsafe link', 'url': 'http://example.com/forum'},
  ],
  'updates': [
    {'date': '2026-10-20', 'title': 'Plugin plaza', 'summary': 'Install on this device or a remote host with one tap.'},
    {
      'date': '2026-10-24',
      'title': 'dsh-go 1.0',
      'summary': 'Local KH Go, remote hosts, plugin marketplace.',
      'url': 'https://example.com/releases',
    },
  ],
});

/// Serves [bodies] by URL; a missing URL is a dead host.
class ScriptedHttp implements UpdateHttp {
  ScriptedHttp(this.bodies, {this.statuses = const {}});

  final Map<String, String> bodies;
  final Map<String, int> statuses;
  final asked = <Uri>[];

  @override
  Future<UpdateHttpResponse> get(
    Uri url, {
    Map<String, String> headers = const {},
    Duration timeout = const Duration(seconds: 15),
  }) async {
    asked.add(url);
    final body = bodies[url.toString()];
    if (body == null) throw const SocketException('unreachable');
    return UpdateHttpResponse(status: statuses[url.toString()] ?? 200, body: Stream.value(utf8.encode(body)));
  }
}
