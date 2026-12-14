import '../tools/agent_tool.dart';
import 'tool_policy.dart';

/// Decides what may happen to a tool call that already passed the gate.
///
/// Rules, in order of importance:
///  * No policy (neither on the tool nor in [overrides]) means denied.
///  * When several policies apply, the most restrictive permission wins. An
///    agent-level override can tighten a tool's own policy but never loosen it.
///  * Conditions can only tighten, never loosen.
///  * A condition that throws is treated as a denial (fail closed).
///  * Execution limits and timeouts take the tightest value declared.
class PolicyEngine {
  const PolicyEngine({this.overrides = const <String, ToolPolicy>{}});

  /// Agent-level policies keyed by tool name.
  final Map<String, ToolPolicy> overrides;

  PolicyDecision evaluate(AgentTool tool, PolicyContext context) {
    final name = tool.name;

    final sources = <(String, ToolPolicy)>[];
    final own = tool.policy;
    if (own != null) sources.add(('tool policy', own));
    final agentOverride = overrides[name];
    if (agentOverride != null) sources.add(('agent override', agentOverride));

    if (sources.isEmpty) {
      return PolicyDecision.deny(
        'Tool "$name" has no policy; denied by default.',
      );
    }

    var permission = ToolPermission.allowed;
    var reason = 'Allowed by policy.';

    // Only a strictly more restrictive demand replaces the current verdict,
    // so the reason always names the first source that reached that level.
    void raise(ToolPermission demanded, String why) {
      if (demanded.index > permission.index) {
        permission = demanded;
        reason = why;
      }
    }

    int? maxExecutions;
    Duration? timeout;

    for (final (label, policy) in sources) {
      switch (policy.permission) {
        case ToolPermission.denied:
          raise(ToolPermission.denied, 'Tool "$name" is denied by its $label.');
        case ToolPermission.requireApproval:
          raise(
            ToolPermission.requireApproval,
            'Tool "$name" requires approval by its $label.',
          );
        case ToolPermission.allowed:
          break;
      }

      final limit = policy.maxExecutions;
      if (limit != null && (maxExecutions == null || limit < maxExecutions)) {
        maxExecutions = limit;
      }

      final policyTimeout = policy.timeout;
      if (policyTimeout != null &&
          (timeout == null || policyTimeout < timeout)) {
        timeout = policyTimeout;
      }
    }

    if (maxExecutions != null && context.executionsSoFar >= maxExecutions) {
      raise(
        ToolPermission.denied,
        'Tool "$name" reached its limit of $maxExecutions '
        'execution(s) per request.',
      );
    }

    for (final (label, policy) in sources) {
      for (final condition in policy.conditions) {
        ToolPermission? demanded;
        try {
          demanded = condition(context);
        } catch (error) {
          raise(
            ToolPermission.denied,
            'A condition in the $label for "$name" threw ($error); '
            'denied (fail closed).',
          );
          continue;
        }
        if (demanded != null) {
          raise(
            demanded,
            demanded == ToolPermission.denied
                ? 'A condition in the $label for "$name" denies this call.'
                : 'A condition in the $label for "$name" requires approval.',
          );
        }
      }
    }

    return switch (permission) {
      ToolPermission.denied => PolicyDecision.deny(reason),
      ToolPermission.requireApproval =>
        PolicyDecision.requireApproval(reason, timeout: timeout),
      ToolPermission.allowed =>
        PolicyDecision.allow(reason: reason, timeout: timeout),
    };
  }
}
