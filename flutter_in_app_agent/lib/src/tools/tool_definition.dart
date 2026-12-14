import 'package:meta/meta.dart';

/// The provider-facing description of a tool: what the model is allowed to see.
@immutable
class ToolDefinition {
  const ToolDefinition({
    required this.name,
    required this.description,
    required this.parameters,
  });

  final String name;
  final String description;

  /// JSON Schema (object) for the arguments.
  final Map<String, dynamic> parameters;
}
