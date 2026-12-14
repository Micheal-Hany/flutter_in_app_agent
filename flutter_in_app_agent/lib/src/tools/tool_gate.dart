import '../core/agent_message.dart';
import 'agent_tool.dart';
import 'schema_validator.dart';
import 'tool_registry.dart';
import 'tool_rejection.dart';

sealed class GateResult {
  const GateResult();
}

/// The call names a registered tool and its arguments are valid. Policy and
/// approval checks still apply before execution (stage 4).
final class GateAccepted extends GateResult {
  const GateAccepted(this.tool, this.call);

  final AgentTool tool;
  final ToolCall call;
}

final class GateRejected extends GateResult {
  const GateRejected(this.rejection);

  final ToolRejection rejection;
}

/// The first check every model-requested call passes through: is the tool
/// registered, and are the arguments valid for its schema? Pure and
/// synchronous; it never executes anything.
class ToolGate {
  const ToolGate(this.registry);

  final ToolRegistry registry;

  GateResult check(ToolCall call) {
    final tool = registry.lookup(call.name);
    if (tool == null) {
      return GateRejected(
        ToolRejection(
          reason: RejectionReason.unknownTool,
          message: 'Tool "${call.name}" is not registered.',
        ),
      );
    }

    final parseError = call.argumentsError;
    if (parseError != null) {
      return GateRejected(
        ToolRejection(
          reason: RejectionReason.invalidArguments,
          message: 'Invalid arguments for tool "${tool.name}".',
          details: [parseError],
        ),
      );
    }

    final errors = SchemaValidator.validate(tool.parameters, call.arguments);
    if (errors.isNotEmpty) {
      return GateRejected(
        ToolRejection(
          reason: RejectionReason.invalidArguments,
          message: 'Invalid arguments for tool "${tool.name}".',
          details: errors,
        ),
      );
    }

    return GateAccepted(tool, call);
  }
}
