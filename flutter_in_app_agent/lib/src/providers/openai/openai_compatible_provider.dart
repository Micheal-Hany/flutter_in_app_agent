import 'dart:convert';

import '../../core/agent_message.dart';
import '../http/dio_json_client.dart';
import '../http/json_http_client.dart';
import '../llm_provider.dart';
import '../provider_support.dart';

/// Adapter for the Chat Completions wire format: OpenAI itself, plus the many
/// servers that speak it (OpenRouter, vLLM, Ollama, Azure-style gateways...).
/// Point [baseUrl] at the one you use.
///
/// Note: OpenAI's newest model families may require the Responses API for tool
/// calling instead of Chat Completions. Check your model's documentation.
class OpenAiCompatibleProvider implements LlmProvider {
  OpenAiCompatibleProvider({
    required this.model,
    required this.credentials,
    JsonHttpClient? client,
    this.baseUrl = 'https://api.openai.com/v1',
    this.name = 'openai',
    this.extraBody = const <String, dynamic>{},
    this.timeout = const Duration(seconds: 60),
  }) : _client = client ?? DioJsonClient();

  @override
  final String name;

  final String model;

  /// Called on every request, so short-lived tokens can be refreshed.
  final CredentialsProvider credentials;

  final String baseUrl;

  /// Vendor-specific fields merged into the request body. The keys this
  /// adapter sets itself (model, messages, tools) always win.
  final Map<String, dynamic> extraBody;

  final Duration timeout;
  final JsonHttpClient _client;

  @override
  Future<LlmResponse> generate(LlmRequest request) async {
    final token = await credentials();

    final body = <String, dynamic>{
      ...extraBody,
      'model': model,
      'messages': _messages(request),
      if (request.tools.isNotEmpty)
        'tools': [
          for (final tool in request.tools)
            {
              'type': 'function',
              'function': {
                'name': tool.name,
                'description': tool.description,
                'parameters': tool.parameters,
              },
            },
        ],
    };

    final json = await postForJson(
      _client,
      provider: name,
      url: Uri.parse('${trimTrailingSlashes(baseUrl)}/chat/completions'),
      headers: {'authorization': 'Bearer $token'},
      body: body,
      timeout: timeout,
    );
    return _parse(json);
  }

  List<Map<String, dynamic>> _messages(LlmRequest request) {
    final system = composeSystemPrompt(request);
    return [
      if (system != null) {'role': 'system', 'content': system},
      for (final message in request.messages) _message(message),
    ];
  }

  Map<String, dynamic> _message(AgentMessage message) {
    switch (message.role) {
      case MessageRole.user:
        return {'role': 'user', 'content': message.content};
      case MessageRole.assistant:
        return {
          'role': 'assistant',
          // Some servers reject an empty string next to tool_calls.
          'content': message.content.isEmpty && message.toolCalls.isNotEmpty
              ? null
              : message.content,
          if (message.toolCalls.isNotEmpty)
            'tool_calls': [
              for (final call in message.toolCalls)
                {
                  'id': call.id,
                  'type': 'function',
                  'function': {
                    'name': call.name,
                    'arguments': jsonEncode(call.arguments),
                  },
                },
            ],
        };
      case MessageRole.tool:
        return {
          'role': 'tool',
          'tool_call_id': message.toolCallId,
          'content': message.content,
        };
    }
  }

  LlmResponse _parse(Map<String, dynamic> json) {
    final choices = json['choices'];
    final first = choices is List && choices.isNotEmpty ? choices.first : null;
    final message = first is Map ? first['message'] : null;
    if (message is! Map) {
      throw LlmProviderException(
        '$name response contained no message.',
        provider: name,
      );
    }

    final content = message['content'];
    final text = content is String ? content : '';

    final calls = <ToolCall>[];
    final rawCalls = message['tool_calls'];
    if (rawCalls is List) {
      for (var i = 0; i < rawCalls.length; i++) {
        final raw = rawCalls[i];
        if (raw is! Map) continue;
        final function = raw['function'];
        if (function is! Map) continue;
        final id = raw['id'];
        final callName = function['name'];
        final parsed = decodeToolArguments(function['arguments']);
        calls.add(
          ToolCall(
            id: id is String && id.isNotEmpty ? id : defaultCallId(),
            name: callName is String ? callName : '',
            arguments: parsed.arguments,
            argumentsError: parsed.error,
          ),
        );
      }
    }

    final usage = parseUsage(json['usage'], 'prompt_tokens', 'completion_tokens');
    return calls.isEmpty
        ? LlmResponse.withText(text, usage: usage)
        : LlmResponse.withToolCalls(calls, text: text, usage: usage);
  }
}
