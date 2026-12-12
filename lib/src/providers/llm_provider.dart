import '../core/agent_message.dart';
import '../tools/tool_definition.dart';

/// Supplies a credential (API key, ephemeral token, broker-issued token) at
/// call time. Providers take this instead of a raw key so the app can fetch
/// short-lived credentials from its own token broker and never embed a
/// permanent secret in the shipped binary.
typedef CredentialsProvider = Future<String> Function();

class TokenUsage {
  const TokenUsage({this.inputTokens = 0, this.outputTokens = 0});

  final int inputTokens;
  final int outputTokens;

  int get totalTokens => inputTokens + outputTokens;
}

class LlmRequest {
  const LlmRequest({
    required this.messages,
    this.tools = const <ToolDefinition>[],
    this.systemPrompt,
  });

  final List<AgentMessage> messages;
  final List<ToolDefinition> tools;
  final String? systemPrompt;
}

class LlmResponse {
  const LlmResponse.withText(this.text, {this.usage})
      : toolCalls = const <ToolCall>[];

  const LlmResponse.withToolCalls(this.toolCalls, {this.text = '', this.usage});

  /// Final assistant text. Empty while the model is requesting tools.
  final String text;

  final List<ToolCall> toolCalls;

  /// Reported by the provider when available.
  final TokenUsage? usage;

  bool get hasToolCalls => toolCalls.isNotEmpty;
}

/// Adapter between the runtime and one LLM vendor. Implementations translate
/// [LlmRequest] to the vendor API and back; they hold no agent logic.
abstract interface class LlmProvider {
  String get name;

  Future<LlmResponse> generate(LlmRequest request);
}
