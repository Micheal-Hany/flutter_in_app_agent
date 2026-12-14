import '../providers/llm_provider.dart';
import '../tools/tool_rejection.dart';
import '../tools/tool_result.dart';
import 'agent_message.dart';

enum ExecutionOutcome {
  /// The model produced a final answer.
  completed,

  /// The caller cancelled via its [CancellationToken].
  cancelled,

  /// A provider or runtime error ended the run.
  failed,

  /// A budget (model calls, tool calls, tokens, cost) was used up.
  budgetExceeded,

  /// The overall execution timeout elapsed.
  timedOut,

  /// The model kept repeating the same tool call.
  loopDetected,
}

/// Everything the runtime reports. Developers subscribe to build debugging
/// UIs or logs; the runtime never depends on a listener being present.
sealed class AgentEvent {
  AgentEvent({required this.executionId, DateTime? timestamp})
      : timestamp = timestamp ?? DateTime.now();

  /// Identifies one request, from the user message to the final reply.
  final String executionId;

  final DateTime timestamp;
}

final class ExecutionStarted extends AgentEvent {
  ExecutionStarted({required super.executionId, super.timestamp});
}

final class LlmRequested extends AgentEvent {
  LlmRequested({
    required super.executionId,
    required this.iteration,
    super.timestamp,
  });

  final int iteration;
}

final class ToolCallRejected extends AgentEvent {
  ToolCallRejected({
    required super.executionId,
    required this.call,
    required this.rejection,
    super.timestamp,
  });

  final ToolCall call;
  final ToolRejection rejection;
}

final class ToolCallStarted extends AgentEvent {
  ToolCallStarted({
    required super.executionId,
    required this.call,
    super.timestamp,
  });

  final ToolCall call;
}

final class ToolCallCompleted extends AgentEvent {
  ToolCallCompleted({
    required super.executionId,
    required this.call,
    required this.result,
    required this.duration,
    super.timestamp,
  });

  final ToolCall call;
  final ToolResult result;
  final Duration duration;
}

final class ApprovalRequested extends AgentEvent {
  ApprovalRequested({
    required super.executionId,
    required this.call,
    super.timestamp,
  });

  final ToolCall call;
}

final class ApprovalResolved extends AgentEvent {
  ApprovalResolved({
    required super.executionId,
    required this.call,
    required this.approved,
    super.timestamp,
  });

  final ToolCall call;
  final bool approved;
}

final class ExecutionFinished extends AgentEvent {
  ExecutionFinished({
    required super.executionId,
    required this.outcome,
    this.error,
    this.iterations = 0,
    this.toolCalls = 0,
    this.usage = const TokenUsage(),
    this.cost = 0,
    super.timestamp,
  });

  final ExecutionOutcome outcome;

  /// Why the run ended early, when it did. Developer-facing.
  final String? error;

  final int iterations;
  final int toolCalls;
  final TokenUsage usage;

  /// From the config's cost estimator; 0 when none is set.
  final double cost;
}
