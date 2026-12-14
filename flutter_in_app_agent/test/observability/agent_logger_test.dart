import 'dart:async';

import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';
import 'package:test/test.dart';

const call = ToolCall(
  id: 'c1',
  name: 'lookup',
  arguments: {'email': 'jane@example.com', 'password': 'hunter2'},
);

void main() {
  test('formats each event kind on one line prefixed by the execution id', () {
    final logger = AgentLogger(sink: (_) {});

    expect(
      logger.format(ExecutionStarted(executionId: 'e1')),
      '[e1] execution started',
    );
    expect(
      logger.format(LlmRequested(executionId: 'e1', iteration: 2)),
      '[e1] model call 2',
    );
    expect(
      logger.format(ToolCallStarted(executionId: 'e1', call: call)),
      '[e1] tool lookup started',
    );
    expect(
      logger.format(
        ApprovalResolved(executionId: 'e1', call: call, approved: false),
      ),
      '[e1] approval declined for lookup',
    );
    expect(
      logger.format(
        ToolCallCompleted(
          executionId: 'e1',
          call: call,
          result: const ToolResult.success(),
          duration: const Duration(milliseconds: 12),
        ),
      ),
      '[e1] tool lookup succeeded in 12ms',
    );
    expect(
      logger.format(
        ToolCallRejected(
          executionId: 'e1',
          call: call,
          rejection: const ToolRejection(
            reason: RejectionReason.policyDenied,
            message: 'Denied.',
          ),
        ),
      ),
      '[e1] tool lookup rejected (policyDenied): Denied.',
    );
    expect(
      logger.format(
        ExecutionFinished(
          executionId: 'e1',
          outcome: ExecutionOutcome.budgetExceeded,
          error: 'Too many calls.',
          iterations: 4,
          toolCalls: 3,
          usage: const TokenUsage(inputTokens: 7, outputTokens: 3),
        ),
      ),
      '[e1] execution budgetExceeded: 4 model calls, 3 tool calls, '
      '10 tokens error=Too many calls.',
    );
  });

  test('leaves arguments out by default', () {
    final logger = AgentLogger(sink: (_) {});
    final line = logger.format(ToolCallStarted(executionId: 'e', call: call));

    expect(line, isNot(contains('jane')));
    expect(line, isNot(contains('args=')));
  });

  test('includes redacted arguments when asked', () {
    final logger = AgentLogger(sink: (_) {}, includeArguments: true);
    final line = logger.format(ToolCallStarted(executionId: 'e', call: call));

    expect(
      line,
      '[e] tool lookup started '
      'args={"email":"[REDACTED:email]","password":"[REDACTED]"}',
    );
  });

  test('redacts failure messages and causes', () {
    final logger = AgentLogger(sink: (_) {});
    final line = logger.format(
      ToolCallCompleted(
        executionId: 'e',
        call: call,
        result: const ToolResult.failure(
          'Could not reach a@b.co',
          code: 'network',
          cause: 'token=abc',
        ),
        duration: Duration.zero,
      ),
    );

    expect(line, contains('code=network'));
    expect(line, contains('error=Could not reach [REDACTED:email]'));
    expect(line, contains('cause=token=[REDACTED]'));
  });

  test('writes events from an attached stream to the sink', () async {
    final lines = <String>[];
    final controller = StreamController<AgentEvent>.broadcast();
    final logger = AgentLogger(sink: lines.add)..attach(controller.stream);

    controller.add(ExecutionStarted(executionId: 'e'));
    await Future<void>.delayed(Duration.zero);
    await logger.detach();
    controller.add(ExecutionStarted(executionId: 'f'));
    await Future<void>.delayed(Duration.zero);

    expect(lines, ['[e] execution started']);
    await controller.close();
  });

  test('shows the cost when there is one', () {
    final logger = AgentLogger(sink: (_) {});
    final line = logger.format(
      ExecutionFinished(
        executionId: 'e',
        outcome: ExecutionOutcome.completed,
        usage: const TokenUsage(inputTokens: 1, outputTokens: 1),
        cost: 0.00123,
      ),
    );

    expect(line, '[e] execution completed: 0 model calls, 0 tool calls, '
        '2 tokens cost=0.00123');
  });
}
