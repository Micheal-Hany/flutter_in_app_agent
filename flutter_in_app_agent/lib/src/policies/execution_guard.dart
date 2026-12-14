import '../core/agent_config.dart';
import '../runtime/execution_state.dart';
import '../tools/tool_rejection.dart';

/// Enforces the per-request limits: model calls, tool calls, tokens, cost and
/// repeated identical calls. Stateless; the counters live in [ExecutionState].
class ExecutionGuard {
  const ExecutionGuard(this.config);

  final AgentConfig config;

  /// Whether another model call may be made, or the reason it may not.
  String? llmBudgetExceeded(ExecutionState state) {
    if (state.llmCalls >= config.maxIterations) {
      return 'Reached the limit of ${config.maxIterations} model calls '
          'for one request.';
    }
    final maxTokens = config.maxTotalTokens;
    if (maxTokens != null && state.totalTokens >= maxTokens) {
      return 'Token budget of $maxTokens used up.';
    }
    final maxCost = config.maxCost;
    if (maxCost != null && state.cost >= maxCost) {
      return 'Cost budget of $maxCost used up.';
    }
    return null;
  }

  /// Whether a tool call that passed policy may run now. [callHash] is the
  /// call's [argumentsHash] (tool name plus arguments).
  ToolRejection? admitToolCall(ExecutionState state, String callHash) {
    if (state.toolCallsStarted >= config.maxToolCalls) {
      return ToolRejection(
        reason: RejectionReason.budgetExceeded,
        message: 'The limit of ${config.maxToolCalls} tool calls for one '
            'request is used up.',
      );
    }
    if (state.repeatCountFor(callHash) >= config.maxRepeatedCalls) {
      return ToolRejection(
        reason: RejectionReason.repeatedCall,
        message: 'The same tool call was repeated '
            '${config.maxRepeatedCalls} times in a row; stopping to avoid a '
            'loop.',
      );
    }
    return null;
  }
}
