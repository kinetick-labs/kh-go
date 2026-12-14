// The diagnostics snapshot as one compact Markdown file. The app writes it
// inside the engine's rootfs (`$DSH_HOME/dsh-app/diagnostics.md`) so the
// agent there can read it by itself when the person reports a problem.

import 'dart:convert';

import '../state/app_info.dart';
import 'diagnostics_bundle.dart';
import 'diagnostics_channel.dart';
import 'redact.dart';

/// Most lines kept from each log tail (the model reads this file, not a zip).
const diagnosticsEngineLines = 80;
const diagnosticsFailureLines = 60;
const diagnosticsErrorLines = 10;
const diagnosticsSystemImeEvents = 12;

/// Hard cap: a diagnostics file that costs more context than this is no
/// longer worth reading. The zip export stays available for everything else.
const diagnosticsMarkdownBytes = 16 * 1024;

/// Renders [s]. Pure: tests build a snapshot and compare, secrets go through
/// [redactDiagnostics] on the way out. The UTF-8 budget includes the notice.
String diagnosticsMarkdown(DiagnosticsSnapshot s, {int maxBytes = diagnosticsMarkdownBytes}) {
  final b = StringBuffer()
    ..writeln('# KH Go local diagnostics')
    ..writeln()
    ..writeln('> App 写在引擎里的环境快照，给排查问题用；已脱敏。生成时间：${_time(s.at)}。')
    ..writeln();
  _systemIme(b, s);
  _environment(b, s);
  _evidence(b, s);
  _connection(b, s);
  _phone(b, s);
  _performance(b, s);
  _errors(b, s);
  _log(b, 'Engine log (tail)', s.engineLog, diagnosticsEngineLines);
  _log(b, 'Log around failure (tail)', s.failureLog, diagnosticsFailureLines);
  final text = redactDiagnostics(b.toString());
  final bytes = utf8.encode(text);
  if (bytes.length <= maxBytes) return text;
  const notice = '\n…（诊断文件过长，已截断；完整内容用 设置 → 诊断 的导出包）\n';
  final noticeBytes = utf8.encode(notice);
  final contentBudget = maxBytes - noticeBytes.length;
  if (contentBudget < 0) return _utf8Prefix(noticeBytes, maxBytes);
  return '${_utf8Prefix(bytes, contentBudget)}$notice';
}

String _utf8Prefix(List<int> bytes, int budget) {
  var end = budget;
  // Both callers pass a budget below the encoded length. Back up to the
  // start of a scalar when the cut would keep only some of its bytes.
  while (end > 0 && (bytes[end] & 0xc0) == 0x80) {
    end--;
  }
  return utf8.decode(bytes.sublist(0, end));
}

void _systemIme(StringBuffer b, DiagnosticsSnapshot s) {
  final evidence = s.systemIme;
  if (evidence == null) return;
  final at = DateTime.fromMillisecondsSinceEpoch(evidence.capturedAt, isUtc: true);
  if (evidence.source == 'ohosWindowGeometry') {
    b
      ..writeln('## Keyboard geometry of this app (manual export, ohosWindowGeometry)')
      ..writeln('- capturedAt: ${at.toIso8601String()} · code: ${evidence.code} · events: ${evidence.events.length}')
      ..writeln('- Only this app’s main window callbacks; last 120 seconds, at most 64 entries; coordinates and sizes in px. Timestamps are when the callback was received, not when the system action occurred.')
      ..writeln('- Does not include input content or system logs; cannot be used to infer other windows, complete floating keyboard trajectories, or internal state of the system input method.');
    if (evidence.events.isEmpty) {
      b.writeln('- No records available; empty records or failures cannot prove keyboard behavior is normal.');
    } else {
      final recent = evidence.events.reversed.take(diagnosticsSystemImeEvents).toList().reversed;
      b.writeln('- 最近${recent.length}条，ZIP保留完整有界记录；同毫秒条目按回调收到顺序排列：');
      for (final event in recent) {
        b.writeln('  - ${event.timestamp} ${event.event} geometry=${jsonEncode(event.geometry)}');
      }
    }
    b.writeln();
    return;
  }

  b
    ..writeln('## System IME evidence (manual, privilegedIme)')
    ..writeln('- capturedAt: ${at.toIso8601String()} · code: ${evidence.code} · events: ${evidence.events.length}')
    ..writeln('- Fixed events only; preceding 120 seconds, maximum 64. Retained capture, not live monitoring.')
    ..writeln('- Requests do not prove keyboard visibility. fromUser=null means unknown, not false.');
  if (evidence.events.isEmpty) {
    b.writeln('- No usable events: empty/failed capture is NOT evidence that the system behaved normally.');
  } else {
    final recent = evidence.events.reversed.take(diagnosticsSystemImeEvents).toList().reversed;
    b.writeln('- Most recent ${recent.length} events (ZIP contains the full bounded capture):');
    for (final event in recent) {
      b.writeln(
        '  - ${event.timestamp} ${event.event} fromUser=${event.fromUser} reason=${event.reason} origin=${event.origin}',
      );
    }
  }
  b.writeln();
}

void _environment(StringBuffer b, DiagnosticsSnapshot s) {
  final st = s.status;
  final app = s.native.app;
  final device = s.native.device;
  final manifest = s.native.manifest;
  b
    ..writeln('## Environment')
    ..writeln('- App：${_join([AppInfo.version, app['versionName'], app['versionCode']?.toString()])}')
    ..writeln('- 设备：${_join([device['manufacturer'], device['brand'], device['model'], _android(device)], mono: true)}')
    ..writeln('- 设备资源：${_join([_mb(device['memoryMb'], '内存'), _mb(device['freeStorageMb'], '剩余存储')])}')
    ..writeln('- ABI：${st.abi ?? '—'}');
  final display = device['display'];
  if (display is Map) {
    final d = {for (final e in display.entries) '${e.key}': e.value};
    b.writeln(
      '- 显示：${_join([if (d['widthPx'] != null && d['heightPx'] != null) '${d['widthPx']}×${d['heightPx']}', if (d['densityDpi'] != null) '${d['densityDpi']}dpi', if (d['density'] != null) '${d['density']}×', if (d['fontScale'] != null) '字号 ${d['fontScale']}'])}',
    );
  }
  if (manifest.isNotEmpty) {
    b.writeln(
      '- 内置运行时：${_join([manifest['runtimeVersion'], manifest['dshVersion'], manifest['nodeVersion']], mono: true)}',
    );
  }
  b
    ..writeln(
      '- 运行时状态：${st.phase.name} · 模式 ${st.mode.name}'
      '${st.safeState.name != 'off' ? ' · 安全模式 ${st.safeState.name}${st.safeReason == null ? '' : '（${st.safeReason}）'}' : ''}'
      '${st.strikes > 0 ? ' · 连续失败 ${st.strikes}' : ''}',
    )
    ..writeln(
      '- 版本：内置 ${_short(st.bundledVersion)} · 已装 ${_short(st.installedVersion)} · KH Go ${st.dshVersion ?? '—'} · Node ${st.nodeVersion ?? '—'}',
    )
    ..writeln(
      '- 启动方式：${st.currentExecutionMode ?? st.launchSelectedMode ?? (st.directEngineEnabled ? 'direct（未观测）' : 'proot')}'
      '${st.launchFailureReason == null ? '' : ' · 最近失败 ${st.launchFailureReason}'}'
      '${st.directEngineFallbackReason == null ? '' : ' · 回退 ${st.directEngineFallbackReason}'}',
    )
    ..writeln('- 引擎地址：${st.baseUrl ?? '—'} (token not returned)');
  if (st.error case final error? when error.isNotEmpty) b.writeln('- 最近错误：$error');
  if (st.networkBlocked) b.writeln('- 系统限制联网：${_time(st.networkBlockedAt ?? s.at)} 起');
  b
    ..writeln()
    ..writeln('## Settings')
    ..writeln(
      '- API Key：${s.settings.hasApiKey ? '已设置' : '未设置'} · 自定义服务商 ${s.settings.customProviderIds.length}'
      ' · 主题 ${s.settings.themeMode.name} · 对话字号 ${s.settings.chatTextScale}',
    )
    ..writeln(
      '- 自动起本机引擎 ${s.settings.autoStartLocal} · 自动批准命令 ${s.settings.autoApproveCommands}'
      ' · 手机存储 ${s.settings.phoneStorage} · 完成后收起过程 ${s.settings.foldCompletedTurns}'
      ' · 可视化回复 ${s.settings.visualReplies}',
    )
    ..writeln();
}

void _connection(StringBuffer b, DiagnosticsSnapshot s) {
  b.writeln('## Connection');
  final entries = s.connection.entries
      .where((e) => e.key != 'history' && e.value != null && '${e.value}'.isNotEmpty)
      .toList();
  if (entries.isEmpty) {
    b.writeln('- No connection currently being observed');
  } else {
    for (final e in entries) {
      b.writeln('- ${e.key}：${e.value}');
    }
  }
  final history = s.connection['history'];
  if (history is Map && history['events'] is List) {
    b.writeln('- 已观察的连接历史（已丢弃 ${history['dropped']} entries; does not represent the complete sequence during observation gaps):');
    for (final event in (history['events'] as List).whereType<Map>()) {
      final fields = [
        '#${event['sequence']}',
        'at=${event['observedAtEpochMs']}',
        '+${event['elapsedMs']}ms',
        '${event['phase']}',
        if (event['step'] != null) '${event['step']}',
        'attempt=${event['attempt']}',
        if (event['transport'] != null) 'transport=${event['transport']}',
        if (event['fallbackReason'] != null) 'fallback=${event['fallbackReason']}',
        if (event['errorKind'] != null) 'error=${event['errorKind']}',
        if (event['retryable'] != null) 'retryable=${event['retryable']}',
        if (event['reasonCode'] != null) 'reason=${event['reasonCode']}',
      ];
      b.writeln('- ${fields.join(' · ')}');
    }
  }
  b.writeln();
}

void _phone(StringBuffer b, DiagnosticsSnapshot s) {
  b.writeln('## Phone control (local)');
  final phone = s.phone;
  if (!phone.ready) {
    b.writeln('- Phone status unavailable');
  } else {
    b
      ..writeln('- 手机操控开关：${phone.enabled} · 桥接监听：${phone.bridgeListening}')
      ..writeln('- 无障碍开关：${phone.a11y.enabled} · 服务已连接：${phone.a11y.serviceConnected}');
  }
  b.writeln();
}

void _performance(StringBuffer b, DiagnosticsSnapshot s) {
  b.writeln('## Performance');
  final p = s.performance;
  if (p.isEmpty) {
    b.writeln('- No samples');
  } else {
    for (final e in p.entries) {
      final value = e.value;
      if (value is Map) {
        b.writeln('- ${e.key}：${value.entries.map((x) => '${x.key}=${x.value}').join(' ')}');
      } else {
        b.writeln('- ${e.key}：$value');
      }
    }
  }
  b.writeln();
}

void _evidence(StringBuffer b, DiagnosticsSnapshot s) {
  if (s.native.evidence.isEmpty) return;
  final evidence = diagnosticEvidenceFacts(s.native.evidence);
  b.writeln('## App failure evidence (retained across restarts)');
  b.writeln('- 可用性：${jsonEncode(evidence['availability'])}');
  for (final key in ['processExits', 'appErrors', 'voiceStages']) {
    final rows = evidence[key];
    if (rows is! List) continue;
    final tail = rows.reversed.take(key == 'voiceStages' ? 8 : 3).toList().reversed;
    for (final row in tail) {
      b.writeln('- $key：${jsonEncode(row)}');
    }
  }
  b.writeln('- No record, or the system does not provide records; this does not mean no failure occurred; exit reasons are not equal to a full crash stack.');
  b.writeln();
}

void _errors(StringBuffer b, DiagnosticsSnapshot s) {
  if (s.appErrors.isEmpty) return;
  b.writeln('## Recent errors (captured in app)');
  for (final e in s.appErrors.reversed.take(diagnosticsErrorLines).toList().reversed) {
    b.writeln('- ${_time(e.at)} · ${e.source.name}：${_firstLine(e.message)}');
  }
  b.writeln();
}

void _log(StringBuffer b, String title, List<String> lines, int maxLines) {
  if (lines.isEmpty) return;
  final tail = lines.length <= maxLines ? lines : lines.sublist(lines.length - maxLines);
  b
    ..writeln('## $title（${lines.length} 行，取最后 ${tail.length} 行）')
    ..writeln('```log')
    ..writeln(tail.join('\n'))
    ..writeln('```')
    ..writeln();
}

String _join(List<Object?> parts, {bool mono = false}) {
  final text = parts.where((p) => p != null && '$p'.trim().isNotEmpty).map((p) => '$p'.trim()).join(' · ');
  return mono && text.isNotEmpty ? '`$text`' : text;
}

String _android(Map<String, Object?> device) {
  final version = device['android'];
  final sdk = device['sdkInt'];
  if (version == null && sdk == null) {
    // HarmonyOS names them itself (OhosDeviceFacts.ets).
    final os = device['osVersion'];
    final api = device['apiVersion'];
    if (os == null && api == null) return '';
    return os == null ? 'API $api' : '$os${api == null ? '' : ' (API $api)'}';
  }
  return version == null ? 'SDK $sdk' : 'Android $version${sdk == null ? '' : ' (SDK $sdk)'}';
}

String _mb(Object? value, String label) {
  if (value is! num) return '';
  return '$label ${value.round()} MB';
}

String _short(String? version) => version == null ? '—' : (version.length > 22 ? version.substring(0, 22) : version);

String _time(DateTime at) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${at.year}-${two(at.month)}-${two(at.day)} ${two(at.hour)}:${two(at.minute)}:${two(at.second)}';
}

String _firstLine(String text) {
  final line = text.split('\n').first.trim();
  return line.length <= 240 ? line : '${line.substring(0, 240)}…';
}
