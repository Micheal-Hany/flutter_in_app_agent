import '../policies/tool_policy.dart';
import '../tools/agent_tool.dart';
import '../tools/tool_context.dart';
import '../tools/tool_result.dart';

typedef ContextRead = Future<Object?> Function(
  ToolContext context,
  Map<String, dynamic> arguments,
);

const Map<String, dynamic> _noArguments = <String, dynamic>{
  'type': 'object',
  'properties': <String, dynamic>{},
};

/// A named piece of app state the agent may read: the current screen, the
/// signed-in user's profile, the cart.
///
/// Context is never pushed into the prompt. The model asks for it, and the
/// request goes through the same pipeline as any tool call: policy (denied
/// unless the provider says otherwise), approval, budgets, tracing. The agent
/// sees it as a tool named `context_<name>`.
abstract class ContextProvider {
  const ContextProvider();

  factory ContextProvider.function({
    required String name,
    required String description,
    required ContextRead read,
    ToolPolicy? policy,
    Set<String>? exposedFields,
    Map<String, dynamic> parameters = _noArguments,
    bool producesUntrustedContent = true,
  }) =>
      FunctionContextProvider(
        name: name,
        description: description,
        read: read,
        policy: policy,
        exposedFields: exposedFields,
        parameters: parameters,
        producesUntrustedContent: producesUntrustedContent,
      );

  /// Letters, digits, `_` and `-`; the tool name becomes `context_<name>`.
  String get name;

  String get description;

  /// Arguments the model may pass (for example which order to read).
  Map<String, dynamic> get parameters => _noArguments;

  /// Denied when null, like every tool.
  ToolPolicy? get policy => null;

  /// If set, only these top-level keys of a returned map (or of each map in a
  /// returned list) reach the model. Everything else is dropped by the
  /// runtime, so a provider that returns a whole record cannot leak extra
  /// fields. Scalars and lists of scalars pass through unchanged.
  Set<String>? get exposedFields => null;

  /// True when the data can include text the app does not control (reviews,
  /// messages). Defaults to true; see [AgentTool.producesUntrustedContent].
  bool get producesUntrustedContent => true;

  /// Returns JSON-encodable data. Throwing reports an unavailable context to
  /// the model without exposing the exception.
  Future<Object?> read(ToolContext context, Map<String, dynamic> arguments);
}

class FunctionContextProvider extends ContextProvider {
  const FunctionContextProvider({
    required this.name,
    required this.description,
    required ContextRead read,
    this.policy,
    this.exposedFields,
    this.parameters = _noArguments,
    this.producesUntrustedContent = true,
  }) : _read = read;

  @override
  final String name;

  @override
  final String description;

  @override
  final ToolPolicy? policy;

  @override
  final Set<String>? exposedFields;

  @override
  final Map<String, dynamic> parameters;

  @override
  final bool producesUntrustedContent;

  final ContextRead _read;

  @override
  Future<Object?> read(ToolContext context, Map<String, dynamic> arguments) =>
      _read(context, arguments);
}

/// Exposes a [ContextProvider] to the agent as a read-only tool.
class ContextTool extends AgentTool {
  const ContextTool(this.provider);

  final ContextProvider provider;

  @override
  String get name => 'context_${provider.name}';

  @override
  String get description => provider.description;

  @override
  Map<String, dynamic> get parameters => provider.parameters;

  @override
  ToolPolicy? get policy => provider.policy;

  @override
  bool get producesUntrustedContent => provider.producesUntrustedContent;

  @override
  Future<ToolResult> execute(
    ToolContext context,
    Map<String, dynamic> arguments,
  ) async {
    final Object? data;
    try {
      data = await provider.read(context, arguments);
    } catch (error) {
      return ToolResult.failure(
        'This context could not be read.',
        code: 'context_unavailable',
        cause: error,
      );
    }
    final fields = provider.exposedFields;
    return ToolResult.success(fields == null ? data : _filter(data, fields));
  }
}

Object? _filter(Object? value, Set<String> fields) {
  if (value is Map<Object?, Object?>) {
    return <String, Object?>{
      for (final entry in value.entries)
        if (fields.contains('${entry.key}')) '${entry.key}': entry.value,
    };
  }
  if (value is List<Object?>) {
    return <Object?>[for (final item in value) _filter(item, fields)];
  }
  return value;
}
