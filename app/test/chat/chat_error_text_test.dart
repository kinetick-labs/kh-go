import 'dart:async';

import 'package:dsh_app/state/chat_error_text.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final cases = <(Object, String)>[
    (const DshTransportException('raw'), 'Failed to connect to engine'),
    (const DshCarrierLostException('raw'), 'Failed to connect to engine'),
    (const DshClosedException(), 'Failed to connect to engine'),
    (TimeoutException('raw'), 'Failed to connect to engine'),
    (const DshHttpException(500, 'raw'), 'Failed to connect to engine'),
    (const DshHttpException(401, 'raw'), 'Failed engine validation'),
    (const DshHttpException(403, 'raw'), 'Failed engine validation'),
    (const DshCarrierRefusedException('AUTH', 'raw'), 'Failed engine validation'),
    for (final (code, reason) in const [
      ('session/not-found', 'This conversation is no longer available'),
      ('session/format-unsupported', 'The current engine is incompatible with this conversation format; export a diagnostic package to investigate'),
      ('session/agent-busy', 'AI is busy. Try again later.'),
      ('session/writer-held', 'This conversation is in use elsewhere'),
      ('session/model-unavailable', 'This model is unavailable right now'),
      ('session/provider-models-unavailable', 'This model is unavailable right now'),
      ('session/attachment-invalid', 'This attachment cannot be sent'),
      ('session/fork-unavailable', 'Cannot branch here'),
      ('FRAME_TOO_LARGE', 'Images too large; select fewer and send again'),
      ('gateway/method-not-found', 'Current engine version does not support this'),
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
      expect(text, reason.isEmpty ? 'Submit failed' : 'Submission failed: $reason');
      for (final raw in ['Exception', '(', ':', 'boom']) {
        expect(text, isNot(contains(raw)));
      }
    });
  }
}
