import 'dart:async';
import 'dart:convert';

import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';
import 'package:test/test.dart';

const lookupSchema = {
  'type': 'object',
  'properties': {
    'email': {'type': 'string'},
  },
  'required': ['email'],
};

AgentTool lookupTool({
  ToolPolicy policy = const ToolPolicy.allow(),
  List<Object?>? seen,
  Future<ToolResult> Function()? run,
}) =>
    AgentTool.function(
      name: 'lookup',
      description: 'looks up a customer',
      parameters: lookupSchema,
      policy: policy,
      execute: (context, arguments) async {
        seen?.add(arguments['email']);
        if (run != null) return run();
        return const ToolResult.success({'found': true});
      },
    );

FlutterInAppAgent makeAgent(
  LlmProvider provider,
  AgentTool tool, {
  ApprovalCallback? approve,
}) =>
    FlutterInAppAgent(
      provider: provider,
      tools: [tool],
      config: const AgentConfig(retryDelay: Duration.zero),
      onApprovalRequest: approve,
    );

LlmResponse lookupCall(String email) =>
    MockProvider.callTool('lookup', {'email': email}, id: 'c1');

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  group('with a real agent run', () {
    test('records the run and redacts arguments, not what the tool sees', () async {
      final seen = <Object?>[];
      final agent = makeAgent(
        MockProvider([
          lookupCall('jane@example.com'),
          const LlmResponse.withText('done'),
        ]),
        lookupTool(seen: seen),
      );
      final recorder = TraceRecorder()..attach(agent.events);

      final result = await agent.run('find jane');
      await settle();

      expect(seen, ['jane@example.com']);
      final trace = recorder.traceFor(result.executionId)!;
      expect(trace.outcome, ExecutionOutcome.completed);
      expect(trace.iterations, 2);
      expect(trace.toolCalls, 1);
      expect(trace.steps, hasLength(2));
      final tool = trace.steps.first.toolCalls.single;
      expect(tool.name, 'lookup');
      expect(tool.status, TraceToolStatus.succeeded);
      expect(tool.duration, isNotNull);
      expect(tool.arguments, {'email': '[REDACTED:email]'});
      expect(trace.render(), isNot(contains('jane@example.com')));
      expect(jsonEncode(trace.toJson()), isNot(contains('jane@example.com')));
      await recorder.detach();
    });

    test('shows an approval that was declined as rejected', () async {
      final agent = makeAgent(
        MockProvider([
          lookupCall('a@b.co'),
          const LlmResponse.withText('ok'),
        ]),
        lookupTool(policy: const ToolPolicy.requireApproval()),
        approve: (request) async => false,
      );
      final recorder = TraceRecorder()..attach(agent.events);

      final result = await agent.run('go');
      await settle();

      final tool =
          recorder.traceFor(result.executionId)!.steps.first.toolCalls.single;
      expect(tool.status, TraceToolStatus.rejected);
      expect(tool.approved, isFalse);
      expect(tool.rejectionReason, RejectionReason.approvalDenied);
      await recorder.detach();
    });

    test('shows an approved call through to success', () async {
      final agent = makeAgent(
        MockProvider([
          lookupCall('a@b.co'),
          const LlmResponse.withText('ok'),
        ]),
        lookupTool(policy: const ToolPolicy.requireApproval()),
        approve: (request) async => true,
      );
      final recorder = TraceRecorder()..attach(agent.events);

      final result = await agent.run('go');
      await settle();

      final tool =
          recorder.traceFor(result.executionId)!.steps.first.toolCalls.single;
      expect(tool.approved, isTrue);
      expect(tool.status, TraceToolStatus.succeeded);
      await recorder.detach();
    });

    test('keeps the redacted internal cause of a failed tool', () async {
      final agent = makeAgent(
        MockProvider([
          lookupCall('a@b.co'),
          const LlmResponse.withText('sorry'),
        ]),
        lookupTool(
          run: () async => throw StateError('db password=hunter2 failed'),
        ),
      );
      final recorder = TraceRecorder()..attach(agent.events);

      final result = await agent.run('go');
      await settle();

      final tool =
          recorder.traceFor(result.executionId)!.steps.first.toolCalls.single;
      expect(tool.status, TraceToolStatus.failed);
      expect(tool.errorCode, 'exception');
      expect(tool.internalError, contains('password=[REDACTED]'));
      expect(tool.internalError, isNot(contains('hunter2')));
      await recorder.detach();
    });

    test('records a rejected unknown tool', () async {
      final agent = makeAgent(
        MockProvider([
          MockProvider.callTool('drop_tables', {}, id: 'c1'),
          const LlmResponse.withText('ok'),
        ]),
        lookupTool(),
      );
      final recorder = TraceRecorder()..attach(agent.events);

      final result = await agent.run('go');
      await settle();

      final tool =
          recorder.traceFor(result.executionId)!.steps.first.toolCalls.single;
      expect(tool.rejectionReason, RejectionReason.unknownTool);
      expect(tool.status, TraceToolStatus.rejected);
      await recorder.detach();
    });

    test('argument recording can be switched off', () async {
      final agent = makeAgent(
        MockProvider([
          lookupCall('a@b.co'),
          const LlmResponse.withText('ok'),
        ]),
        lookupTool(),
      );
      final recorder = TraceRecorder(includeArguments: false)
        ..attach(agent.events);

      final result = await agent.run('go');
      await settle();

      final tool =
          recorder.traceFor(result.executionId)!.steps.first.toolCalls.single;
      expect(tool.arguments, isNull);
      expect(tool.name, 'lookup');
      await recorder.detach();
    });
  });

  group('with synthetic events', () {
    test('keeps only the newest maxTraces traces', () {
      final recorder = TraceRecorder(maxTraces: 2);
      for (final id in ['a', 'b', 'c']) {
        recorder.handle(ExecutionStarted(executionId: id));
      }

      expect(recorder.traces.map((t) => t.executionId), ['b', 'c']);
      expect(recorder.traceFor('a'), isNull);
    });

    test('redacts the finish error and fills the summary', () {
      final recorder = TraceRecorder();
      recorder
        ..handle(ExecutionStarted(executionId: 'x'))
        ..handle(
          ExecutionFinished(
            executionId: 'x',
            outcome: ExecutionOutcome.failed,
            error: 'provider rejected a@b.co',
            iterations: 3,
            toolCalls: 2,
            usage: const TokenUsage(inputTokens: 10, outputTokens: 5),
            cost: 0.25,
          ),
        );

      final trace = recorder.traceFor('x')!;
      expect(trace.isFinished, isTrue);
      expect(trace.error, 'provider rejected [REDACTED:email]');
      expect(trace.usage.totalTokens, 15);
      expect(trace.cost, 0.25);
      expect(trace.duration, isNotNull);
    });

    test('tolerates attaching mid-run', () {
      final recorder = TraceRecorder();
      recorder.handle(
        ToolCallStarted(
          executionId: 'late',
          call: const ToolCall(id: 'c', name: 'lookup'),
        ),
      );

      final trace = recorder.traceFor('late')!;
      expect(trace.steps.single.iteration, 0);
      expect(trace.steps.single.toolCalls.single.name, 'lookup');
    });

    test('calls onUpdate for every event', () {
      var updates = 0;
      final recorder = TraceRecorder(onUpdate: (_) => updates++);
      recorder
        ..handle(ExecutionStarted(executionId: 'x'))
        ..handle(LlmRequested(executionId: 'x', iteration: 1));

      expect(updates, 2);
    });

    test('detach stops recording', () async {
      final controller = StreamController<AgentEvent>.broadcast();
      final recorder = TraceRecorder()..attach(controller.stream);

      controller.add(ExecutionStarted(executionId: 'one'));
      await settle();
      await recorder.detach();
      controller.add(ExecutionStarted(executionId: 'two'));
      await settle();

      expect(recorder.traces.map((t) => t.executionId), ['one']);
      await controller.close();
    });

    test('render has a unicode and an ascii form', () {
      final recorder = TraceRecorder();
      recorder
        ..handle(ExecutionStarted(executionId: 'x'))
        ..handle(LlmRequested(executionId: 'x', iteration: 1))
        ..handle(
          ToolCallStarted(
            executionId: 'x',
            call: const ToolCall(id: 'c', name: 'lookup'),
          ),
        );
      final trace = recorder.traceFor('x')!;

      expect(trace.render(), contains('└─ model call 1'));
      expect(trace.render(), contains('lookup [running]'));
      final ascii = trace.render(ascii: true);
      expect(ascii, contains(r'\- model call 1'));
      expect(ascii, isNot(contains('└')));
    });
  });
}
