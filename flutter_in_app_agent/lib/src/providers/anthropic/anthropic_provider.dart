import '../../core/agent_message.dart';
import '../http/dio_json_client.dart';
import '../http/json_http_client.dart';
import '../llm_provider.dart';
import '../provider_support.dart';

/// Adapter for the Anthropic Messages API.
class AnthropicProvider implements LlmProvider {
  AnthropicProvider({
    required this.model,
    required this.credentials,
    JsonHttpClient? client,
    this.baseUrl = 'https://api.anthropic.com/v1',
    this.name = 'anthropic',
    this.maxTokens = 4096,
    this.anthropicVersion = '2023-06-01',
    this.extraBody = const <String, dynamic>{},
    this.timeout = const Duration(seconds: 120),
  }) : _client = client ?? DioJsonClient();

  @override
  final String name;

  final String model;

  /// Called on every request, so short-lived tokens can be refreshed.
  final CredentialsProvider credentials;

  final String baseUrl;

  /// The API requires an explicit output limit.
  final int maxTokens;

  final String anthropicVersion;
  final Map<String, dynamic> extraBody;
  final Duration timeout;
  final JsonHttpClient _client;

  @override
  Future<LlmResponse> generate(LlmRequest request) async {
    final token = await credentials();
    final system = composeSystemPrompt(request);

    final body = <String, dynamic>{
      ...extraBody,
      'model': model,
      'max_tokens': maxTokens,
      if (system != null) 'system': system,
      'messages': _messages(request.messages),
      if (request.tools.isNotEmpty)
        'tools': [
          for (final tool in request.tools)
            {
              'name': tool.name,
              'description': tool.description,
              'input_schema': tool.parameters,
            },
        ],
    };

    final json = await postForJson(
      _client,
      provider: name,
      url: Uri.parse('${trimTrailingSlashes(baseUrl)}/messages'),
      headers: {'x-api-key': token, 'anthropic-version': anthropicVersion},
      body: body,
      timeout: timeout,
    );
    return _parse(json);
  }

  List<Map<String, dynamic>> _messages(List<AgentMessage> messages) {
    final result = <Map<String, dynamic>>[];
    var lastWasToolResult = false;

    for (final message in messages) {
      switch (message.role) {
        case MessageRole.user:
          result.add({'role': 'user', 'content': message.content});
          lastWasToolResult = false;
        case MessageRole.assistant:
          final blocks = <Map<String, dynamic>>[
            if (message.content.isNotEmpty)
              {'type': 'text', 'text': message.content},
            for (final call in message.toolCalls)
              {
                'type': 'tool_use',
                'id': call.id,
                'name': call.name,
                'input': call.arguments,
              },
          ];
          if (blocks.isNotEmpty) {
            result.add({'role': 'assistant', 'content': blocks});
          }
          lastWasToolResult = false;
        case MessageRole.tool:
          // All results for one assistant turn share a single user message.
          final block = <String, dynamic>{
            'type': 'tool_result',
            'tool_use_id': message.toolCallId,
            if (message.content.isNotEmpty) 'content': message.content,
            if (message.isError) 'is_error': true,
          };
          if (lastWasToolResult) {
            (result.last['content'] as List<Map<String, dynamic>>).add(block);
          } else {
            result.add({
              'role': 'user',
              'content': <Map<String, dynamic>>[block],
            });
          }
          lastWasToolResult = true;
      }
    }
    return result;
  }

  LlmResponse _parse(Map<String, dynamic> json) {
    final content = json['content'];
    final text = StringBuffer();
    final calls = <ToolCall>[];

    if (content is List) {
      for (final block in content) {
        if (block is! Map) continue;
        final type = block['type'];
        if (type == 'text' && block['text'] is String) {
          text.write(block['text'] as String);
        } else if (type == 'tool_use') {
          final id = block['id'];
          final callName = block['name'];
          final input = block['input'];
          calls.add(
            ToolCall(
              id: id is String && id.isNotEmpty ? id : defaultCallId(),
              name: callName is String ? callName : '',
              arguments: input is Map
                  ? Map<String, dynamic>.from(input)
                  : <String, dynamic>{},
              argumentsError:
                  input is Map ? null : 'Tool input was not a JSON object.',
            ),
          );
        }
      }
    }

    // A reply cut off by the output limit may hold half-written tool input.
    // Never act on it.
    if (json['stop_reason'] == 'max_tokens' && calls.isNotEmpty) {
      throw LlmProviderException(
        '$name stopped at the max_tokens limit while requesting a tool call; '
        'the call may be incomplete. Raise maxTokens.',
        provider: name,
      );
    }

    final usage = parseUsage(json['usage'], 'input_tokens', 'output_tokens');
    return calls.isEmpty
        ? LlmResponse.withText(text.toString(), usage: usage)
        : LlmResponse.withToolCalls(calls, text: text.toString(), usage: usage);
  }
}
