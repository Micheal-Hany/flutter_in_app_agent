import 'tool_policy.dart';

/// Ready-made [PolicyCondition]s for the common cases. Write your own for
/// anything else: a condition is just a function from [PolicyContext] to a
/// demanded [ToolPermission] (or null for "no opinion").
abstract final class PolicyConditions {
  /// Demands approval once the run has read untrusted content, such as tool
  /// output. This is the guard against injected instructions: whatever the
  /// model was talked into, the user still confirms the sensitive step.
  static ToolPermission? requireApprovalWhenTainted(PolicyContext context) =>
      context.taintedContext ? ToolPermission.requireApproval : null;

  /// Demands approval whenever [test] is true, for example when an order
  /// total passes a threshold.
  static PolicyCondition requireApprovalWhen(
    bool Function(PolicyContext context) test,
  ) =>
      (context) => test(context) ? ToolPermission.requireApproval : null;

  /// Denies the call whenever [test] is true.
  static PolicyCondition denyWhen(bool Function(PolicyContext context) test) =>
      (context) => test(context) ? ToolPermission.denied : null;
}
