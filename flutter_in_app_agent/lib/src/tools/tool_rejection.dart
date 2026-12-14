import 'package:meta/meta.dart';

/// Why a tool call never reached `execute`.
enum RejectionReason {
  /// The name is not in the registry (exact match only).
  unknownTool,

  /// The arguments do not satisfy the tool's JSON Schema.
  invalidArguments,

  /// Policy denied the call (explicitly, by default, or by a limit).
  policyDenied,

  /// Policy requires approval but the app gave the agent no way to ask.
  approvalUnavailable,

  /// The user declined.
  approvalDenied,

  /// The approval was expired, already used, or bound to different arguments.
  approvalInvalid,

  /// A budget (tool calls, iterations, tokens, cost) is used up.
  budgetExceeded,

  /// The same call was repeated too many times in a row.
  repeatedCall,

  /// The execution was cancelled before the call ran.
  cancelled,
}

@immutable
class ToolRejection {
  const ToolRejection({
    required this.reason,
    required this.message,
    this.details = const <String>[],
  });

  final RejectionReason reason;
  final String message;

  /// Machine-readable specifics, e.g. one entry per schema violation.
  final List<String> details;

  @override
  String toString() => 'ToolRejection(${reason.name}: $message $details)';
}
