import 'package:dsh_app/ui/chat/widgets/turn_failure_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final cases = <String?, String>{
    'AUTH': 'API key is invalid or expired',
    'INVALID_CREDENTIAL': 'API key is invalid or expired',
    'QUOTA': 'Insufficient balance',
    'ACCOUNT_QUOTA': 'Account quota used up',
    'RATE_LIMIT': 'Too many requests. Try again later.',
    'CONTEXT_WINDOW_EXCEEDED': 'Chat too long. If /compact fails, try a new chat or model.',
    'SERVER': 'Model service temporarily unavailable',
    'HTTP_503': 'Model service temporarily unavailable',
    'TIMEOUT': 'Model response timed out',
    'TRANSPORT': 'Couldn’t reach the model service',
    'EMPTY_RESPONSE': 'The model returned no content',
    // KH Go 0.2.1-rc.4's listed-catalog refusals (llm-deepseek refuseListedModel).
    'CLIENT_UPGRADE_REQUIRED': 'This model needs a newer engine',
    'MODEL_UNSUPPORTED': 'This model isn’t available',
    'UNSUPPORTED_REASONING_EFFORT': 'This model does not support the selected reasoning effort. Change the effort or model.',
    null: 'Something went wrong this turn',
    'unknown: raw exception': 'Something went wrong this turn',
  };
  for (final entry in cases.entries) {
    test('${entry.key}', () => expect(turnFailureText(entry.key), entry.value));
  }

  group('AUTH says which kind', () {
    for (final message in const [
      '403 {"error":{"type":"permission_denied"}}',
      'OpenAI API error: 403 forbidden',
      'permission_error: this key cannot use this model',
    ]) {
      test(message, () => expect(turnFailureText('AUTH', message: message), 'Credentials unavailable or permission denied'));
    }
    for (final message in const [null, '', '401 invalid api key', 'authentication_error: expired']) {
      test('$message', () => expect(turnFailureText('AUTH', message: message), 'API key is invalid or expired'));
    }
    test('the message only matters for AUTH', () {
      expect(turnFailureText('INVALID_CREDENTIAL', message: '403'), 'API key is invalid or expired');
      expect(turnFailureText('SERVER', message: '403'), turnFailureText('SERVER'));
    });
  });
}
