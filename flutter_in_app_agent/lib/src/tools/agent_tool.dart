import '../policies/tool_policy.dart';
import 'tool_context.dart';
import 'tool_definition.dart';
import 'tool_result.dart';

typedef ToolExecute = Future<ToolResult> Function(
  ToolContext context,
  Map<String, dynamic> arguments,
);

/// A capability the host app exposes to the agent.
///
/// Two ways to define one:
///  * extend this class and override the members, or
///  * use [AgentTool.function] for an inline definition.
abstract class AgentTool {
  const AgentTool();

  factory AgentTool.function({
    required String name,
    required String description,
    required Map<String, dynamic> parameters,
    required ToolExecute execute,
    ToolPolicy? policy,
    bool producesUntrustedContent = true,
  }) =>
      FunctionTool(
        name: name,
        description: description,
        parameters: parameters,
        execute: execute,
        policy: policy,
        producesUntrustedContent: producesUntrustedContent,
      );

  /// Unique, exact-match identifier: `[A-Za-z_][A-Za-z0-9_-]{0,63}`.
  String get name;

  String get description;

  /// JSON Schema with `"type": "object"`. Arguments are validated strictly
  /// against it; properties it does not declare are rejected.
  Map<String, dynamic> get parameters;

  /// The tool's own policy. A tool with no policy here and no agent-level
  /// override is denied by default.
  ToolPolicy? get policy => null;

  /// Whether this tool's output can contain text the app does not control
  /// (product descriptions, reviews, messages, web content). After such a
  /// tool runs, the execution is marked tainted and conditional policies can
  /// demand approval for sensitive follow-up actions. Defaults to true: a tool
  /// must opt out explicitly, e.g. one that only reads local settings.
  bool get producesUntrustedContent => true;

  Future<ToolResult> execute(
    ToolContext context,
    Map<String, dynamic> arguments,
  );

  ToolDefinition get definition => ToolDefinition(
        name: name,
        description: description,
        parameters: parameters,
      );
}

/// Inline [AgentTool]; see [AgentTool.function].
class FunctionTool extends AgentTool {
  FunctionTool({
    required this.name,
    required this.description,
    required this.parameters,
    required ToolExecute execute,
    this.policy,
    this.producesUntrustedContent = true,
  }) : _execute = execute;

  @override
  final String name;

  @override
  final String description;

  @override
  final Map<String, dynamic> parameters;

  @override
  final ToolPolicy? policy;

  @override
  final bool producesUntrustedContent;

  final ToolExecute _execute;

  @override
  Future<ToolResult> execute(
    ToolContext context,
    Map<String, dynamic> arguments,
  ) =>
      _execute(context, arguments);
}
