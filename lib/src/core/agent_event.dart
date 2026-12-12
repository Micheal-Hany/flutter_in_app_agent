import '../tools/tool_rejection.dart';
import '../tools/tool_result.dart';
import 'agent_message.dart';

enum ExecutionOutcome { completed, cancelled, failed, budgetExceeded }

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

final class ExecutionFinished extends AgentEvent {
  ExecutionFinished({
    required super.executionId,
    required this.outcome,
    super.timestamp,
  });

  final ExecutionOutcome outcome;
}
