import 'package:meta/meta.dart';

/// What the runtime may do with a tool call.
///
/// The declaration order is the restrictiveness order, least to most. The
/// precedence rule ("the most restrictive policy wins") relies on it, so do
/// not reorder.
enum ToolPermission {
  /// Execute automatically.
  allowed,

  /// Ask the user first. Approval is bound to the exact call.
  requireApproval,

  /// Never execute.
  denied;

  /// The more restrictive of the two.
  static ToolPermission mostRestrictive(ToolPermission a, ToolPermission b) =>
      a.index >= b.index ? a : b;
}

/// What a condition can see when a policy is evaluated for a call.
@immutable
class PolicyContext {
  const PolicyContext({
    required this.toolName,
    required this.arguments,
    required this.executionId,
    this.taintedContext = false,
    this.executionsSoFar = 0,
  });

  final String toolName;
  final Map<String, dynamic> arguments;
  final String executionId;

  /// True once this execution has read untrusted content (tool output).
  final bool taintedContext;

  /// How many times this tool has already run in this execution.
  final int executionsSoFar;
}

/// A conditional rule. Returns the permission it demands for this call, or
/// null when it has no opinion. Conditions can only tighten a policy: the
/// effective permission is the most restrictive of the base permission and
/// every demand.
typedef PolicyCondition = ToolPermission? Function(PolicyContext context);

/// A tool's declared rules. Constructed with [denied] by default: a policy
/// that does not say otherwise permits nothing.
@immutable
class ToolPolicy {
  const ToolPolicy({
    this.permission = ToolPermission.denied,
    this.maxExecutions,
    this.timeout,
    this.conditions = const <PolicyCondition>[],
  });

  const ToolPolicy.allow({
    this.maxExecutions,
    this.timeout,
    this.conditions = const <PolicyCondition>[],
  }) : permission = ToolPermission.allowed;

  const ToolPolicy.requireApproval({
    this.maxExecutions,
    this.timeout,
    this.conditions = const <PolicyCondition>[],
  }) : permission = ToolPermission.requireApproval;

  const ToolPolicy.deny()
      : permission = ToolPermission.denied,
        maxExecutions = null,
        timeout = null,
        conditions = const <PolicyCondition>[];

  final ToolPermission permission;

  /// Maximum executions of this tool per request (per execution id).
  /// Null means no tool-specific limit; the global budget still applies.
  final int? maxExecutions;

  final Duration? timeout;

  final List<PolicyCondition> conditions;
}

/// The result of evaluating policies for one call.
@immutable
class PolicyDecision {
  const PolicyDecision(this.permission, this.reason, {this.timeout});

  const PolicyDecision.allow({
    String reason = 'Allowed by policy.',
    Duration? timeout,
  }) : this(ToolPermission.allowed, reason, timeout: timeout);

  const PolicyDecision.requireApproval(String reason, {Duration? timeout})
      : this(ToolPermission.requireApproval, reason, timeout: timeout);

  const PolicyDecision.deny(String reason)
      : this(ToolPermission.denied, reason);

  final ToolPermission permission;

  /// Human-readable explanation. Surfaced in traces and developer errors.
  final String reason;

  /// The execution timeout to enforce: the tightest one any applicable
  /// policy declared. Null means the policies set none.
  final Duration? timeout;

  bool get isAllowed => permission == ToolPermission.allowed;
  bool get needsApproval => permission == ToolPermission.requireApproval;
  bool get isDenied => permission == ToolPermission.denied;
}
