import 'dart:collection';

import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';

class RecordedRequest {
  RecordedRequest(this.url, this.headers, this.body);

  final Uri url;
  final Map<String, String> headers;
  final Map<String, dynamic> body;
}

/// A [JsonHttpClient] that replays queued responses and records requests.
/// A queued item may be a [JsonHttpResponse] or an object to throw.
class FakeJsonHttpClient implements JsonHttpClient {
  FakeJsonHttpClient(Iterable<Object> responses)
      : _responses = Queue<Object>.of(responses);

  FakeJsonHttpClient.ok(Map<String, dynamic> body)
      : this(<Object>[JsonHttpResponse(statusCode: 200, body: body)]);

  FakeJsonHttpClient.status(int statusCode, Object? body)
      : this(<Object>[JsonHttpResponse(statusCode: statusCode, body: body)]);

  final Queue<Object> _responses;
  final List<RecordedRequest> requests = <RecordedRequest>[];

  RecordedRequest get last => requests.last;

  @override
  Future<JsonHttpResponse> postJson(
    Uri url, {
    required Map<String, String> headers,
    required Map<String, dynamic> body,
    Duration? timeout,
  }) async {
    requests.add(RecordedRequest(url, headers, body));
    if (_responses.isEmpty) {
      throw StateError('FakeJsonHttpClient has no queued response.');
    }
    final next = _responses.removeFirst();
    if (next is JsonHttpResponse) return next;
    throw next;
  }
}

List<dynamic> asList(Object? value) => value! as List<dynamic>;

Map<String, dynamic> asMap(Object? value) =>
    Map<String, dynamic>.from(value! as Map<dynamic, dynamic>);

const ToolDefinition searchTool = ToolDefinition(
  name: 'search_products',
  description: 'Search products by name.',
  parameters: {
    'type': 'object',
    'properties': {
      'query': {'type': 'string'},
    },
    'required': ['query'],
  },
);

const LlmRequest firstTurn = LlmRequest(
  systemPrompt: 'You are a shopping assistant.',
  messages: [AgentMessage.user('find fries')],
  tools: [searchTool],
);

/// user -> assistant tool call -> tool result.
const List<AgentMessage> toolRoundTrip = [
  AgentMessage.user('find fries'),
  AgentMessage.assistant(
    toolCalls: [
      ToolCall(id: 'c1', name: 'search_products', arguments: {'query': 'fries'}),
    ],
  ),
  AgentMessage.tool(toolCallId: 'c1', content: '{"count":2}'),
];
