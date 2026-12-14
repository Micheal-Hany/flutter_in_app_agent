import 'package:meta/meta.dart';

import '../providers/llm_provider.dart';
import 'agent_event.dart';

/// What `FlutterInAppAgent.run` returns. It never throws for runtime
/// problems; inspect [outcome].
@immutable
class AgentResult {
  const AgentResult({
    required this.executionId,
    required this.outcome,
    this.text = '',
    this.error,
    this.iterations = 0,
    this.toolCalls = 0,
    this.usage = const TokenUsage(),
    this.cost = 0,
  });

  final String executionId;
  final ExecutionOutcome outcome;

  /// The model's final answer. Empty unless [outcome] is completed.
  final String text;

  /// Why the run stopped early, for any outcome other than completed.
  final String? error;

  /// Model calls made.
  final int iterations;

  /// Tool calls actually run (rejected calls are not counted).
  final int toolCalls;

  final TokenUsage usage;

  /// Estimated cost, if the config has a cost estimator.
  final double cost;

  bool get isCompleted => outcome == ExecutionOutcome.completed;
}
