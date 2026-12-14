import 'package:dsh_app/ui/chat/widgets/turn_failure_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final cases = <String?, String>{
    'AUTH': 'API Key is invalid or expired',
    'INVALID_CREDENTIAL': 'API Key is invalid or expired',
    'QUOTA': 'Insufficient balance',
    'ACCOUNT_QUOTA': 'Account quota exhausted',
    'RATE_LIMIT': 'Too many requests. Try again later.',
    'CONTEXT_WINDOW_EXCEEDED': 'The conversation is too long. If /compact also fails, start a new conversation or switch models',
    'SERVER': 'Model service temporarily unavailable',
    'HTTP_503': 'Model service temporarily unavailable',
    'TIMEOUT': 'Model response timed out',
    'TRANSPORT': 'Failed to connect to model service',
    'EMPTY_RESPONSE': 'The model returned no content',
    // KH Go 0.2.1-rc.4's listed-catalog refusals (llm-deepseek refuseListedModel).
    'CLIENT_UPGRADE_REQUIRED': 'This model requires a newer engine',
    'MODEL_UNSUPPORTED': 'Current model unavailable',
    'UNSUPPORTED_REASONING_EFFORT': 'The current model does not support this reasoning level; adjust the level or switch models',
    null: 'An error occurred in this round',
    'unknown: raw exception': 'An error occurred in this round',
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
      test(message, () => expect(turnFailureText('AUTH', message: message), 'Credentials unavailable or insufficient permissions'));
    }
    for (final message in const [null, '', '401 invalid api key', 'authentication_error: expired']) {
      test('$message', () => expect(turnFailureText('AUTH', message: message), 'API Key is invalid or expired'));
    }
    test('the message only matters for AUTH', () {
      expect(turnFailureText('INVALID_CREDENTIAL', message: '403'), 'API Key is invalid or expired');
      expect(turnFailureText('SERVER', message: '403'), turnFailureText('SERVER'));
    });
  });
}
