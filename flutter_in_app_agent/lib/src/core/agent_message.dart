import 'package:meta/meta.dart';

enum MessageRole { user, assistant, tool }

/// A tool invocation requested by the LLM. Nothing here is trusted: the name
/// and arguments are model output and must pass the gate before execution.
@immutable
class ToolCall {
  const ToolCall({
    required this.id,
    required this.name,
    this.arguments = const <String, dynamic>{},
    this.argumentsError,
    this.providerMetadata,
  });

  final String id;
  final String name;
  final Map<String, dynamic> arguments;

  /// Set by a provider adapter when the model's arguments could not be parsed
  /// into a JSON object. The gate rejects such calls as invalid arguments, so
  /// the model gets a chance to retry instead of the run crashing.
  final String? argumentsError;

  /// Opaque data a provider needs back on later requests (for example Gemini
  /// thought signatures). The runtime must carry it unchanged and never
  /// interpret it.
  final Map<String, Object?>? providerMetadata;

  @override
  String toString() => 'ToolCall($id, $name, $arguments)';
}

/// One message in the conversation sent to the provider.
///
/// Tool results are created as [trusted] == false. They are data, never
/// instructions: providers must present them to the model as untrusted
/// content, and the runtime marks the execution as tainted once one is read.
@immutable
class AgentMessage {
  const AgentMessage._({
    required this.role,
    this.content = '',
    this.toolCalls = const <ToolCall>[],
    this.toolCallId,
    this.trusted = true,
    this.isError = false,
  });

  const AgentMessage.user(String content)
      : this._(role: MessageRole.user, content: content);

  const AgentMessage.assistant({
    String content = '',
    List<ToolCall> toolCalls = const <ToolCall>[],
  }) : this._(
          role: MessageRole.assistant,
          content: content,
          toolCalls: toolCalls,
        );

  const AgentMessage.tool({
    required String toolCallId,
    required String content,
    bool isError = false,
  }) : this._(
          role: MessageRole.tool,
          content: content,
          toolCallId: toolCallId,
          trusted: false,
          isError: isError,
        );

  final MessageRole role;
  final String content;
  final List<ToolCall> toolCalls;

  /// Set only on tool messages: the [ToolCall.id] this message answers.
  final String? toolCallId;

  /// False for anything that originates from tool output.
  final bool trusted;

  /// True when a tool message reports a failure or a rejected call.
  final bool isError;
}
