import 'agent_tool.dart';
import 'tool_definition.dart';

final RegExp _validToolName = RegExp(r'^[A-Za-z_][A-Za-z0-9_-]{0,63}$');

/// The allowlist of tools the model may ask for. Anything not registered
/// here cannot run; lookup is exact (no trimming, no case folding).
class ToolRegistry {
  ToolRegistry([Iterable<AgentTool> tools = const <AgentTool>[]]) {
    tools.forEach(register);
  }

  final Map<String, AgentTool> _tools = <String, AgentTool>{};

  /// Throws [ArgumentError] for a malformed name, a duplicate name, or a
  /// parameter schema that is not an object schema.
  void register(AgentTool tool) {
    final name = tool.name;
    if (!_validToolName.hasMatch(name)) {
      throw ArgumentError.value(
        name,
        'tool.name',
        'must match ${_validToolName.pattern}',
      );
    }
    if (_tools.containsKey(name)) {
      throw ArgumentError.value(name, 'tool.name', 'is already registered');
    }
    if (tool.parameters['type'] != 'object') {
      throw ArgumentError.value(
        name,
        'tool.parameters',
        'schema for "$name" must have "type": "object"',
      );
    }
    _tools[name] = tool;
  }

  AgentTool? lookup(String name) => _tools[name];

  Iterable<AgentTool> get tools => _tools.values;

  /// What gets sent to the provider.
  List<ToolDefinition> get definitions =>
      _tools.values.map((tool) => tool.definition).toList(growable: false);
}
