import 'package:meta/meta.dart';

/// Why a tool call never reached `execute`.
///
/// Later stages add policy denial, approval refusal, budget and duplicate
/// reasons here.
enum RejectionReason {
  /// The name is not in the registry (exact match only).
  unknownTool,

  /// The arguments do not satisfy the tool's JSON Schema.
  invalidArguments,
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
