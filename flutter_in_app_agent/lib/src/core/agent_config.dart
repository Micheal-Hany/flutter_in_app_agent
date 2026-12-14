import 'package:meta/meta.dart';

import '../providers/llm_provider.dart';

/// Limits and behaviour of one agent. Every limit applies per request
/// (one `run` call), not per session.
@immutable
class AgentConfig {
  const AgentConfig({
    this.systemPrompt,
    this.maxIterations = 10,
    this.maxToolCalls = 8,
    this.maxRepeatedCalls = 2,
    this.executionTimeout = const Duration(minutes: 2),
    this.toolResultMaxChars = 8000,
    this.maxTotalTokens,
    this.maxCost,
    this.costEstimator,
    this.providerRetries = 2,
    this.retryDelay = const Duration(milliseconds: 500),
    this.approvalTtl = const Duration(minutes: 2),
  });

  final String? systemPrompt;

  /// Maximum model calls in one request.
  final int maxIterations;

  /// Maximum tool calls actually run in one request.
  final int maxToolCalls;

  /// How many identical consecutive tool calls (same tool, same arguments)
  /// may run before the execution is stopped as a loop.
  final int maxRepeatedCalls;

  /// Wall-clock limit for the whole request, including waiting for models,
  /// tools and approvals.
  final Duration executionTimeout;

  /// Tool results longer than this are cut before reaching the model.
  final int toolResultMaxChars;

  /// Stops the request once reported token usage reaches this total.
  final int? maxTotalTokens;

  /// Stops the request once the estimated cost reaches this amount. Needs a
  /// [costEstimator].
  final double? maxCost;

  /// Turns token usage into a cost. Supplied by the app because prices
  /// change; the package never hard-codes them.
  final double Function(TokenUsage usage)? costEstimator;

  /// Retries for provider failures marked retryable.
  final int providerRetries;

  final Duration retryDelay;

  /// How long a user has to answer an approval prompt.
  final Duration approvalTtl;
}
