import '../../core/agent_message.dart';
import '../http/dio_json_client.dart';
import '../http/json_http_client.dart';
import '../llm_provider.dart';
import '../provider_support.dart';

/// Key under [ToolCall.providerMetadata] holding Gemini's thought signature.
/// Gemini 3 and later reject follow-up requests that drop it.
const String kGeminiThoughtSignature = 'gemini.thoughtSignature';

/// Adapter for the Gemini `generateContent` REST API.
class GeminiProvider implements LlmProvider {
  GeminiProvider({
    required this.model,
    required this.credentials,
    JsonHttpClient? client,
    this.baseUrl = 'https://generativelanguage.googleapis.com/v1beta',
    this.name = 'gemini',
    this.extraBody = const <String, dynamic>{},
    this.timeout = const Duration(seconds: 60),
    this.idGenerator = defaultCallId,
  }) : _client = client ?? DioJsonClient();

  @override
  final String name;

  /// Model id, with or without the `models/` prefix.
  final String model;

  /// Called on every request, so short-lived tokens can be refreshed.
  final CredentialsProvider credentials;

  final String baseUrl;
  final Map<String, dynamic> extraBody;
  final Duration timeout;

  /// Gemini function calls carry no id, so one is generated per call.
  final String Function() idGenerator;

  final JsonHttpClient _client;

  @override
  Future<LlmResponse> generate(LlmRequest request) async {
    final token = await credentials();
    final system = composeSystemPrompt(request);
    final modelPath = model.startsWith('models/') ? model : 'models/$model';

    final body = <String, dynamic>{
      ...extraBody,
      if (system != null)
        'systemInstruction': {
          'parts': [
            {'text': system},
          ],
        },
      'contents': _contents(request.messages),
      if (request.tools.isNotEmpty)
        'tools': [
          {
            'functionDeclarations': [
              for (final tool in request.tools)
                {
                  'name': tool.name,
                  'description': tool.description,
                  'parameters': _schema(tool.parameters),
                },
            ],
          },
        ],
    };

    final json = await postForJson(
      _client,
      provider: name,
      url: Uri.parse(
        '${trimTrailingSlashes(baseUrl)}/$modelPath:generateContent',
      ),
      headers: {'x-goog-api-key': token},
      body: body,
      timeout: timeout,
    );
    return _parse(json);
  }

  List<Map<String, dynamic>> _contents(List<AgentMessage> messages) {
    final callNames = <String, String>{};
    final contents = <Map<String, dynamic>>[];
    var lastWasToolResult = false;

    for (final message in messages) {
      switch (message.role) {
        case MessageRole.user:
          contents.add({
            'role': 'user',
            'parts': [
              {'text': message.content},
            ],
          });
          lastWasToolResult = false;
        case MessageRole.assistant:
          final parts = <Map<String, dynamic>>[];
          if (message.content.isNotEmpty) parts.add({'text': message.content});
          for (final call in message.toolCalls) {
            callNames[call.id] = call.name;
            final part = <String, dynamic>{
              'functionCall': {'name': call.name, 'args': call.arguments},
            };
            final signature = call.providerMetadata?[kGeminiThoughtSignature];
            if (signature is String) part['thoughtSignature'] = signature;
            parts.add(part);
          }
          if (parts.isEmpty) parts.add({'text': ''});
          contents.add({'role': 'model', 'parts': parts});
          lastWasToolResult = false;
        case MessageRole.tool:
          final part = <String, dynamic>{
            'functionResponse': {
              'name': callNames[message.toolCallId] ?? 'unknown_tool',
              'response': _responseObject(message),
            },
          };
          if (lastWasToolResult) {
            (contents.last['parts'] as List<Map<String, dynamic>>).add(part);
          } else {
            contents.add({
              'role': 'user',
              'parts': <Map<String, dynamic>>[part],
            });
          }
          lastWasToolResult = true;
      }
    }
    return contents;
  }

  /// Gemini requires `functionResponse.response` to be a JSON object.
  Map<String, dynamic> _responseObject(AgentMessage message) {
    final decoded = tryDecodeJson(message.content);
    if (message.isError) return {'error': decoded ?? message.content};
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    return {'result': decoded ?? message.content};
  }

  /// Gemini's schema dialect rejects some JSON Schema keywords. They are
  /// dropped from what is sent; the runtime still enforces them locally.
  Map<String, dynamic> _schema(Map<String, dynamic> node) {
    final result = <String, dynamic>{};
    for (final entry in node.entries) {
      final key = entry.key;
      final value = entry.value;
      if (key == 'additionalProperties' || key == r'$schema') continue;
      if (key == 'properties' && value is Map) {
        result[key] = {
          for (final property in value.entries)
            '${property.key}': property.value is Map
                ? _schema(Map<String, dynamic>.from(property.value as Map<dynamic, dynamic>))
                : property.value,
        };
      } else if (key == 'items' && value is Map) {
        result[key] = _schema(Map<String, dynamic>.from(value));
      } else {
        result[key] = value;
      }
    }
    return result;
  }

  LlmResponse _parse(Map<String, dynamic> json) {
    final candidates = json['candidates'];
    final first = candidates is List && candidates.isNotEmpty
        ? candidates.first
        : null;
    if (first is! Map) {
      throw LlmProviderException(
        '$name returned no candidates (promptFeedback: '
        '${json['promptFeedback']}).',
        provider: name,
      );
    }

    final content = first['content'];
    final parts = content is Map ? content['parts'] : null;

    final text = StringBuffer();
    final calls = <ToolCall>[];
    if (parts is List) {
      for (final part in parts) {
        if (part is! Map) continue;
        final functionCall = part['functionCall'];
        if (functionCall is Map) {
          final callName = functionCall['name'];
          final args = functionCall['args'];
          final signature = part['thoughtSignature'];
          calls.add(
            ToolCall(
              id: idGenerator(),
              name: callName is String ? callName : '',
              arguments: args is Map
                  ? Map<String, dynamic>.from(args)
                  : <String, dynamic>{},
              providerMetadata: signature is String
                  ? <String, Object?>{kGeminiThoughtSignature: signature}
                  : null,
            ),
          );
        } else if (part['thought'] != true && part['text'] is String) {
          text.write(part['text'] as String);
        }
      }
    }

    final usage = parseUsage(
      json['usageMetadata'],
      'promptTokenCount',
      'candidatesTokenCount',
    );
    return calls.isEmpty
        ? LlmResponse.withText(text.toString(), usage: usage)
        : LlmResponse.withToolCalls(calls, text: text.toString(), usage: usage);
  }
}
