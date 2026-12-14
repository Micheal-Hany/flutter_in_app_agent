import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';
import 'package:test/test.dart';

void main() {
  final redactor = DefaultRedactor();

  group('DefaultRedactor text rules', () {
    test('redacts emails', () {
      expect(
        redactor.redact('contact john.doe@example.com now'),
        'contact [REDACTED:email] now',
      );
    });

    test('redacts a Luhn-valid card number, with or without spaces', () {
      expect(
        redactor.redact('card 4111 1111 1111 1111 ok'),
        'card [REDACTED:card] ok',
      );
      expect(redactor.redact('4111111111111111'), '[REDACTED:card]');
    });

    test('leaves a long number that fails the Luhn check alone', () {
      expect(redactor.redact('id 4111111111111112'), 'id 4111111111111112');
    });

    test('redacts international and local phone numbers', () {
      expect(redactor.redact('call +20 101 234 5678'), 'call [REDACTED:phone]');
      expect(redactor.redact('call 01012345678'), 'call [REDACTED:phone]');
    });

    test('does not touch prices, dates or order numbers', () {
      const text = r'Total: $1,299.99 on 2026-12-13 10:30, order #12345, 3 items';
      expect(redactor.redact(text), text);
    });

    test('redacts bearer tokens', () {
      expect(
        redactor.redact('Authorization: Bearer abc123def456ghi789'),
        'Authorization: Bearer [REDACTED:token]',
      );
    });

    test('redacts provider API keys', () {
      expect(
        redactor.redact('key sk-abcdefghijklmnop1234'),
        'key [REDACTED:api_key]',
      );
      expect(
        redactor.redact('key sk-ant-api03-abcdefghijklmnop'),
        'key [REDACTED:api_key]',
      );
      expect(
        redactor.redact('key AIza${'a' * 35}'),
        'key [REDACTED:api_key]',
      );
    });

    test('redacts the value of password-like pairs and keeps the key', () {
      expect(
        redactor.redact('password=hunter2&user=bob'),
        'password=[REDACTED]&user=bob',
      );
      expect(
        redactor.redact('{"api_key": "abc123"}'),
        '{"api_key": "[REDACTED]"}',
      );
      expect(redactor.redact('Password: Hunter2'), 'Password: [REDACTED]');
      expect(
        redactor.redact('access_token=xyz'),
        'access_token=[REDACTED]',
      );
    });

    test('is idempotent', () {
      const text = 'a@b.co password=x 4111111111111111 +20 101 234 5678';
      final once = redactor.redact(text);
      expect(redactor.redact(once), once);
    });

    test('custom rules run in addition to the defaults', () {
      final custom = DefaultRedactor(
        extraRules: [
          RedactionRule(name: 'order', pattern: RegExp(r'ORD-\d+')),
        ],
      );
      expect(
        custom.redact('ORD-123 for a@b.co'),
        '[REDACTED:order] for [REDACTED:email]',
      );
    });
  });

  group('DefaultRedactor keys and structures', () {
    test('recognises sensitive keys regardless of style', () {
      for (final key in [
        'password',
        'apiKey',
        'api_key',
        'Authorization',
        'access-token',
        'cvv',
        'cardNumber',
        'pin',
      ]) {
        expect(redactor.isSensitiveKey(key), isTrue, reason: key);
      }
      for (final key in ['name', 'shipping', 'item', 'quantity']) {
        expect(redactor.isSensitiveKey(key), isFalse, reason: key);
      }
    });

    test('extra sensitive keys match across naming styles', () {
      final custom = DefaultRedactor(extraSensitiveKeys: ['nationalId']);
      expect(custom.isSensitiveKey('national_id'), isTrue);
      expect(custom.isSensitiveKey('NationalID'), isTrue);
    });

    test('redactValue walks maps and lists without changing the input', () {
      final input = <String, Object?>{
        'email': 'a@b.co',
        'password': 'x',
        'count': 3,
        'nested': <String, Object?>{
          'note': 'call me on bob@x.org',
          'list': ['+20 101 234 5678', 5, null],
        },
      };

      final output = redactor.redactValue(input);

      expect(output, {
        'email': '[REDACTED:email]',
        'password': '[REDACTED]',
        'count': 3,
        'nested': {
          'note': 'call me on [REDACTED:email]',
          'list': ['[REDACTED:phone]', 5, null],
        },
      });
      expect(input['email'], 'a@b.co');
      expect(input['password'], 'x');
    });
  });

  test('NoRedactor records everything as is', () {
    const none = NoRedactor();
    expect(none.redact('a@b.co'), 'a@b.co');
    final value = {'password': 'x'};
    expect(none.redactValue(value), same(value));
  });
}
