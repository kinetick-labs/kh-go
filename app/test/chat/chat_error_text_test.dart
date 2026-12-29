import 'dart:async';

import 'package:kh_app/state/chat_error_text.dart';
import 'package:kh_client/kh_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final cases = <(Object, String)>[
    (const DshTransportException('raw'), 'Can’t reach the engine'),
    (const DshCarrierLostException('raw'), 'Can’t reach the engine'),
    (const DshClosedException(), 'Can’t reach the engine'),
    (TimeoutException('raw'), 'Can’t reach the engine'),
    (const DshHttpException(500, 'raw'), 'Can’t reach the engine'),
    (const DshHttpException(401, 'raw'), 'Engine authentication failed'),
    (const DshHttpException(403, 'raw'), 'Engine authentication failed'),
    (const DshCarrierRefusedException('AUTH', 'raw'), 'Engine authentication failed'),
    for (final (code, reason) in const [
      ('session/not-found', 'This chat is gone'),
      ('session/format-unsupported', 'This engine can’t read this chat’s log format. Export diagnostics to check.'),
      ('session/agent-busy', 'AI is busy. Try again later.'),
      ('session/writer-held', 'This chat is in use elsewhere'),
      ('session/model-unavailable', 'This model is unavailable'),
      ('session/provider-models-unavailable', 'This model is unavailable'),
      ('session/attachment-invalid', 'Can’t send this attachment'),
      ('session/fork-unavailable', 'Can’t branch here'),
      ('agent-preset/invalid', 'A plugin in this preset didn’t load'),
      ('agent-preset/not-found', 'This preset can’t be found'),
      ('agent-preset/no-default', 'This preset can’t be found'),
      ('FRAME_TOO_LARGE', 'Images are too large. Send fewer at once.'),
      ('gateway/method-not-found', 'Not supported by this engine version'),
    ])
      (DshRemoteException(code, 'Exception(raw): boom'), reason),
    (const DshRemoteException('gateway/internal', 'boom'), ''),
    (const DshRemoteException('x', 'boom'), ''),
    (StateError('Exception(raw): boom'), ''),
  ];
  for (var i = 0; i < cases.length; i++) {
    test('maps display error $i without raw details', () {
      final (error, reason) = cases[i];
      final text = chatErrorText(error, action: 'Submit failed');
      expect(text, reason.isEmpty ? 'Submit failed' : 'Submit failed: $reason');
      for (final raw in ['Exception', '(', 'boom']) {
        expect(text, isNot(contains(raw)));
      }
      expect(text, isNot(contains('Dsh')));
      expect(text, isNot(contains('TimeoutException')));
      expect(text, isNot(contains('StateError')));
    });
  }

  group('detail', () {
    test('an unrecognized Host error keeps its code and message for the banner', () {
      final error = chatError(
        const DshRemoteException('gateway/internal', 'failed to create session: EACCES /root/workspace'),
        action: 'New chat failed',
      );
      expect(error.text, 'New chat failed');
      expect(error.detail, 'gateway/internal\nfailed to create session: EACCES /root/workspace');
    });

    test('a recognized one keeps them too, with its details', () {
      final error = chatError(
        const DshRemoteException('agent-preset/invalid', 'local-adb-link: failed', {'agentPreset': 'standard'}),
        action: 'Send failed',
      );
      expect(error.text, 'Send failed: A plugin in this preset didn’t load');
      expect(error.detail, 'agent-preset/invalid\nlocal-adb-link: failed\n{"agentPreset":"standard"}');
    });

    test('a preset the Host no longer has is named (#3685: its plugin did not load)', () {
      final error = chatError(
        const DshRemoteException('agent-preset/not-found', 'Unknown agent preset: ops-ptc', {
          'agentPreset': 'ops-ptc',
          'available': ['standard'],
        }),
        action: 'Send failed',
      );
      expect(
        error.text,
        'Send failed: Preset “ops-ptc” isn’t available. The plugin that provides it may have been removed or may not work with this engine version',
      );
    });

    test('any other error is its own text', () {
      expect(chatError(StateError('not connected'), action: 'New chat failed').detail, 'Bad state: not connected');
    });
  });

  group('log fields', () {
    test('a Host code of the Host shape is kept for other remote failures', () {
      for (final code in ['gateway/internal', 'agent-preset/invalid', 'session/conflict']) {
        final error = DshRemoteException(code, 'SYNTHETIC_MESSAGE_PRIVATE');
        expect(chatFailureCategory(error), 'remote_other');
        expect(chatFailureCode(error), ' code=$code');
      }
    });

    test('any other code, and every message, stays out', () {
      for (final error in <Object>[
        const DshRemoteException('SYNTHETIC_CODE_PRIVATE', 'SYNTHETIC_MESSAGE_PRIVATE'),
        const DshRemoteException('UPLOAD_LIMIT', 'SYNTHETIC_MESSAGE_PRIVATE'),
        const DshRemoteException('a/b c', 'SYNTHETIC_MESSAGE_PRIVATE'),
        const DshRemoteException('session/writer-held', 'SYNTHETIC_MESSAGE_PRIVATE'),
        const DshTransportException('SYNTHETIC_MESSAGE_PRIVATE'),
        StateError('SYNTHETIC_MESSAGE_PRIVATE'),
      ]) {
        expect(chatFailureCode(error), isEmpty, reason: '$error');
      }
      expect(chatFailureCategory(const DshRemoteException('session/writer-held', '')), 'session_writer_held');
    });
  });
}
