import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';
import 'package:test/test.dart';

void main() {
  late DateTime now;
  late ApprovalManager manager;

  setUp(() {
    now = DateTime(2026, 1, 1, 12);
    manager = ApprovalManager(
      ttl: const Duration(minutes: 2),
      clock: () => now,
    );
  });

  ApprovalRequest open([Map<String, dynamic> arguments = const {'item': 'x'}]) =>
      manager.open(
        executionId: 'e1',
        toolName: 'checkout',
        arguments: arguments,
        reason: 'sensitive',
      );

  ApprovalVerdict consume(
    ApprovalRequest request, {
    String executionId = 'e1',
    String toolName = 'checkout',
    Map<String, dynamic> arguments = const {'item': 'x'},
  }) =>
      manager.consume(
        request,
        executionId: executionId,
        toolName: toolName,
        arguments: arguments,
      );

  group('approval', () {
    test('is approved when execution, tool and arguments all match', () {
      expect(consume(open()), ApprovalVerdict.approved);
    });

    test('is single-use', () {
      final request = open();

      expect(consume(request), ApprovalVerdict.approved);
      expect(consume(request), ApprovalVerdict.alreadyUsed);
    });

    test('is invalid when the arguments changed', () {
      final request = open();

      expect(
        consume(request, arguments: {'item': 'something else'}),
        ApprovalVerdict.mismatch,
      );
    });

    test('a failed attempt burns the approval', () {
      final request = open();

      consume(request, arguments: {'item': 'something else'});

      expect(consume(request), ApprovalVerdict.alreadyUsed);
    });

    test('is invalid for a different tool', () {
      expect(consume(open(), toolName: 'delete_account'), ApprovalVerdict.mismatch);
    });

    test('is invalid for a different execution', () {
      expect(consume(open(), executionId: 'e2'), ApprovalVerdict.mismatch);
    });

    test('expires after the ttl', () {
      final request = open();

      now = now.add(const Duration(minutes: 3));

      expect(consume(request), ApprovalVerdict.expired);
    });

    test('is still valid just before the ttl', () {
      final request = open();

      now = now.add(const Duration(minutes: 1, seconds: 59));

      expect(consume(request), ApprovalVerdict.approved);
    });

    test('a request this manager never opened is unknown', () {
      final other = ApprovalManager(clock: () => now);
      final foreign = other.open(
        executionId: 'e1',
        toolName: 'checkout',
        arguments: const {'item': 'x'},
        reason: 'sensitive',
      );

      expect(consume(foreign), ApprovalVerdict.unknown);
    });

    test('a forged copy cannot widen what was approved', () {
      final real = open();
      final forged = ApprovalRequest(
        id: real.id,
        executionId: 'e1',
        toolName: 'checkout',
        arguments: const {'item': 'everything'},
        argumentsHash: argumentsHash('checkout', const {'item': 'everything'}),
        reason: 'sensitive',
        expiresAt: now.add(const Duration(days: 365)),
      );

      expect(
        consume(forged, arguments: {'item': 'everything'}),
        ApprovalVerdict.mismatch,
      );
    });
  });

  group('argumentsHash', () {
    test('ignores key order', () {
      expect(
        argumentsHash('t', {'a': 1, 'b': 2}),
        argumentsHash('t', {'b': 2, 'a': 1}),
      );
    });

    test('treats 2 and 2.0 as the same number', () {
      expect(argumentsHash('t', {'n': 2}), argumentsHash('t', {'n': 2.0}));
    });

    test('differs when a value differs', () {
      expect(
        argumentsHash('t', {'n': 2}),
        isNot(argumentsHash('t', {'n': 3})),
      );
    });

    test('differs when the tool differs', () {
      expect(
        argumentsHash('a', {'n': 2}),
        isNot(argumentsHash('b', {'n': 2})),
      );
    });

    test('covers nested structures', () {
      expect(
        argumentsHash('t', {
          'items': [
            {'id': 1, 'qty': 2},
          ],
        }),
        isNot(
          argumentsHash('t', {
            'items': [
              {'id': 1, 'qty': 3},
            ],
          }),
        ),
      );
    });
  });
}
