import 'dart:convert';

import 'package:dsh_app/state/chat_state.dart';
import 'package:dsh_client/dsh_client.dart';

final _t0 = DateTime(2026, 10, 23, 14, 30);

UserChatItem user(int seq, String text) =>
    UserChatItem(seq: seq, time: _t0, text: text, images: const [], files: const []);

AssistantChatItem assistant(
  int seq,
  String text, {
  String reasoning = '',
  String? rowKey,
  bool streaming = false,
  bool interrupted = false,
  bool isFinalAnswer = false,
}) => AssistantChatItem(
  id: streaming ? 'd$seq' : 'a$seq',
  rowKey: rowKey,
  seq: streaming ? null : seq,
  text: text,
  reasoning: reasoning,
  streaming: streaming,
  interrupted: interrupted,
  isFinalAnswer: isFinalAnswer,
);

ToolChatItem tool(
  String id,
  String name,
  Map<String, Object?> args, {
  ToolStatus status = ToolStatus.succeeded,
  String result = '',
  Object? meta,
  ApprovalRequest? pending,
}) => ToolChatItem(
  callId: id,
  name: name,
  arguments: jsonEncode(args),
  status: status,
  resultParts: result.isEmpty ? const [] : [TextPart(result)],
  meta: meta,
  pendingApproval: pending,
);

const sandboxRefusal =
    'Error: sandbox mode "workspace-write" is requested but no sandbox backend '
    'is usable on this host; refusing to run the command unconfined. Install '
    'bubblewrap or run a Landlock-enforcing kernel';

final approval = ApprovalRequest(
  eventId: 'evt-approval-1',
  sessionId: 's1',
  toolName: 'bash',
  callId: 'call-test',
  reason: 'escalate sandbox to danger-full-access: run the auth tests',
);

const _fixMarkdown = '''**Cause**: the submit button only disables after the request returns; the `await` between two taps lets the second tap into `submit()` as well. Fix approach: 1. Set `_submitting = true` immediately upon entering `submit()` 2. Reset it in `finally` after the request finishes ```dart Future<void> submit() async { if (_submitting) return; _submitting = true; try { await _api.login(email, password); } finally { _submitting = false; } } ```''';

const _oldSubmit = '''Future<void> submit() async {
  final result = await _api.login(email, password);
  _submitting = false;
  state = result;
}''';

const _newSubmit = '''Future<void> submit() async {
  if (_submitting) return;
  _submitting = true;
  try {
    state = await _api.login(email, password);
  } finally {
    _submitting = false;
  }
}''';

/// A finished exchange: reasoning, two tool rows, Markdown with code, an
/// edit with a diff count, the Android sandbox refusal and a pending approval.
ChatState conversationState() {
  final items = <ChatItem>[
    user(1, 'Double-tapping the login button submits repeatedly; help me find where the problem is and fix it while you are at it.'),
    assistant(2, 'Let me look at the login controller and the relevant call sites first.', reasoning: 'The user says login submits repeatedly. Read login_controller.dart first, then search for call sites of submit.'),
    tool(
      'call-read',
      'read',
      {'file_path': '/root/workspace/app/lib/auth/login_controller.dart'},
      result: '<path>…</path>',
      meta: {
        'path': 'app/lib/auth/login_controller.dart',
        'offset': 1,
        'lines': [
          for (final (i, line) in _oldSubmit.split('\n').indexed) {'number': 40 + i, 'text': line},
        ],
        'totalLines': 88,
        'lang': 'dart',
      },
    ),
    tool('call-grep', 'grep', {
      'pattern': 'submit\\(',
      'path': '/root/workspace/app/lib',
    }, result: 'lib/auth/login_page.dart:52:  onPressed: controller.submit,'),
    assistant(3, _fixMarkdown),
    tool('call-edit', 'edit', {
      'file_path': '/root/workspace/app/lib/auth/login_controller.dart',
      'old_string': _oldSubmit,
      'new_string': _newSubmit,
    }, result: 'The file has been updated.'),
    assistant(4, 'Fixed. Run the login-related tests to confirm.'),
    tool(
      'call-sandbox',
      'bash',
      {'command': 'flutter test test/auth', 'description': 'Run login-related tests'},
      status: ToolStatus.failed,
      result: sandboxRefusal,
    ),
    tool(
      'call-test',
      'bash',
      {'command': 'flutter test test/auth', 'description': 'Run login-related tests', 'sandbox_permissions': 'danger-full-access'},
      status: ToolStatus.awaitingApproval,
      pending: approval,
    ),
  ];
  return ChatState(
    items: items,
    running: true,
    title: 'Fix repeated login submission',
    approvals: [approval],
    loading: false,
    model: const ModelSelection(provider: 'deepseek-official', model: 'deepseek-v4-pro', reasoningEffort: 'high'),
  );
}

/// Mid-stream: a collapsed tool group, then an answer still arriving.
ChatState streamingState() {
  final items = <ChatItem>[
    user(1, 'How are the tests organized in this project?'),
    tool('c1', 'glob', {'pattern': '**/*_test.dart'}, result: '12 files'),
    tool('c2', 'read', {'file_path': '/root/workspace/app/test/widget_test.dart'}),
    tool('c3', 'bash', {'command': 'flutter test --reporter compact'}, result: '\x1B[32m+42\x1B[0m: All tests passed!'),
    assistant(
      2,
      '测试分成三层:\n\n- **单元测试**放在 `test/unit/`,只测纯 Dart 逻辑;\n'
      '- **组件测试**在 `test/widgets/`,用 `pumpWidget` 渲染单个页面;\n'
      '- Integration tests live in `integration_test/` and need a real device or emulator',
      reasoning: 'Find the test files first, then look at the results.',
      streaming: true,
    ),
  ];
  return ChatState(
    items: items,
    running: true,
    title: 'Test structure',
    loading: false,
    model: const ModelSelection(provider: 'deepseek-official', model: 'deepseek-flash', reasoningEffort: 'low'),
  );
}

/// The same conversation after 'Allow all for this conversation': the pending call runs on.
ChatState autoApproveState() {
  final base = conversationState();
  return ChatState(
    items: base.items,
    running: true,
    title: base.title,
    approvals: base.approvals,
    loading: false,
    model: base.model,
    autoApprove: true,
    autoAnswered: {approval.eventId},
  );
}
