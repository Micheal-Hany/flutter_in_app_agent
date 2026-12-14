import 'dart:async';

import '../core/agent_event.dart';
import '../core/agent_message.dart';
import 'execution_trace.dart';
import 'redactor.dart';

/// Builds an [ExecutionTrace] per request from the agent's event stream.
///
/// Everything stored is redacted first. Tools and the model are not affected:
/// redaction only changes what is recorded here.
///
/// ```dart
/// final recorder = TraceRecorder()..attach(agent.events);
/// final result = await agent.run('...');
/// print(recorder.traceFor(result.executionId)!.render());
/// ```
class TraceRecorder {
  TraceRecorder({
    Redactor? redactor,
    this.maxTraces = 20,
    this.includeArguments = true,
    this.onUpdate,
  })  : redactor = redactor ?? DefaultRedactor(),
        assert(maxTraces > 0, 'maxTraces must be positive');

  final Redactor redactor;

  /// Oldest traces are dropped beyond this many.
  final int maxTraces;

  /// Set to false to record tool names and outcomes but no arguments.
  final bool includeArguments;

  /// Called after every event with the trace it changed.
  final void Function(ExecutionTrace trace)? onUpdate;

  final Map<String, ExecutionTrace> _traces = <String, ExecutionTrace>{};
  StreamSubscription<AgentEvent>? _subscription;

  /// Oldest first.
  List<ExecutionTrace> get traces =>
      List<ExecutionTrace>.unmodifiable(_traces.values);

  ExecutionTrace? traceFor(String executionId) => _traces[executionId];

  void clear() => _traces.clear();

  /// Starts recording [events], replacing any earlier attachment.
  void attach(Stream<AgentEvent> events) {
    _subscription?.cancel();
    _subscription = events.listen(handle);
  }

  Future<void> detach() async {
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
  }

  void handle(AgentEvent event) {
    final trace = _traceFor(event);
    switch (event) {
      case ExecutionStarted():
        break;
      case LlmRequested(:final iteration):
        trace.steps.add(
          TraceStep(iteration: iteration, startedAt: event.timestamp),
        );
      case ApprovalRequested(:final call):
        _tool(trace, call).status = TraceToolStatus.awaitingApproval;
      case ApprovalResolved(:final call, :final approved):
        _tool(trace, call)
          ..approved = approved
          ..status =
              approved ? TraceToolStatus.approved : TraceToolStatus.rejected;
      case ToolCallStarted(:final call):
        _tool(trace, call).status = TraceToolStatus.running;
      case ToolCallCompleted(:final call, :final result, :final duration):
        final tool = _tool(trace, call)
          ..duration = duration
          ..status = result.isSuccess
              ? TraceToolStatus.succeeded
              : TraceToolStatus.failed;
        if (!result.isSuccess) {
          tool
            ..errorCode = result.errorCode
            ..error = _redactNullable(result.error)
            ..internalError =
                result.cause == null ? null : redactor.redact('${result.cause}');
        }
      case ToolCallRejected(:final call, :final rejection):
        _tool(trace, call)
          ..status = TraceToolStatus.rejected
          ..rejectionReason = rejection.reason
          ..rejectionMessage = _joinRedacted(
            rejection.message,
            rejection.details,
          );
      case ExecutionFinished(
          :final outcome,
          :final error,
          :final iterations,
          :final toolCalls,
          :final usage,
          :final cost,
        ):
        trace
          ..finishedAt = event.timestamp
          ..outcome = outcome
          ..error = _redactNullable(error)
          ..iterations = iterations
          ..toolCalls = toolCalls
          ..usage = usage
          ..cost = cost;
    }
    onUpdate?.call(trace);
  }

  ExecutionTrace _traceFor(AgentEvent event) {
    final existing = _traces[event.executionId];
    if (existing != null) return existing;
    final trace = ExecutionTrace(
      executionId: event.executionId,
      startedAt: event.timestamp,
    );
    _traces[event.executionId] = trace;
    while (_traces.length > maxTraces) {
      _traces.remove(_traces.keys.first);
    }
    return trace;
  }

  TraceToolCall _tool(ExecutionTrace trace, ToolCall call) {
    if (trace.steps.isEmpty) {
      trace.steps.add(TraceStep(iteration: 0, startedAt: trace.startedAt));
    }
    final step = trace.steps.last;
    for (final existing in step.toolCalls) {
      if (existing.id == call.id) return existing;
    }
    final tool = TraceToolCall(
      id: call.id,
      name: call.name,
      arguments: includeArguments ? redactor.redactValue(call.arguments) : null,
    );
    step.toolCalls.add(tool);
    return tool;
  }

  String? _redactNullable(String? text) =>
      text == null ? null : redactor.redact(text);

  String _joinRedacted(String message, List<String> details) {
    final all = <String>[message, ...details];
    return redactor.redact(all.join('; '));
  }
}
