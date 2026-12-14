import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';
import 'package:flutter_in_app_agent/src/providers/provider_support.dart';
import 'package:test/test.dart';

import 'fake_http_client.dart';

AnthropicProvider providerFor(FakeJsonHttpClient client) => AnthropicProvider(
      model: 'test-model',
      credentials: () async => 'sk-ant-test',
      client: client,
    );

Map<String, dynamic> reply(
  List<Map<String, dynamic>> content, {
  String stopReason = 'end_turn',
}) =>
    {
      'content': content,
      'stop_reason': stopReason,
      'usage': {'input_tokens': 12, 'output_tokens': 8},
    };

void main() {
  group('request', () {
    test('posts to /messages with the API key and version headers', () async {
      final client = FakeJsonHttpClient.ok(reply([
        {'type': 'text', 'text': 'hi'},
      ]));

      await providerFor(client).generate(firstTurn);

      expect(client.last.url.toString(), 'https://api.anthropic.com/v1/messages');
      expect(client.last.headers['x-api-key'], 'sk-ant-test');
      expect(client.last.headers['anthropic-version'], '2023-06-01');
    });

    test('sends max_tokens, system prompt and tools', () async {
      final client = FakeJsonHttpClient.ok(reply([
        {'type': 'text', 'text': 'hi'},
      ]));

      await providerFor(client).generate(firstTurn);

      expect(client.last.body['model'], 'test-model');
      expect(client.last.body['max_tokens'], 4096);
      expect(client.last.body['system'], contains('You are a shopping assistant.'));
      expect(client.last.body['system'], contains(kUntrustedDataNotice));
      final tool = asMap(asList(client.last.body['tools']).single);
      expect(tool['name'], 'search_products');
      expect(tool['input_schema'], searchTool.parameters);
    });

    test('maps a tool round trip', () async {
      final client = FakeJsonHttpClient.ok(reply([
        {'type': 'text', 'text': 'done'},
      ]));

      await providerFor(client).generate(
        const LlmRequest(messages: toolRoundTrip, tools: [searchTool]),
      );

      final messages = asList(client.last.body['messages']);
      final assistant = asMap(messages[1]);
      expect(assistant['role'], 'assistant');
      final toolUse = asMap(asList(assistant['content']).single);
      expect(toolUse['type'], 'tool_use');
      expect(toolUse['id'], 'c1');
      expect(toolUse['input'], {'query': 'fries'});

      final result = asMap(messages[2]);
      expect(result['role'], 'user');
      final block = asMap(asList(result['content']).single);
      expect(block['type'], 'tool_result');
      expect(block['tool_use_id'], 'c1');
      expect(block['content'], '{"count":2}');
      expect(block.containsKey('is_error'), isFalse);
    });

    test('groups parallel results into one user message and flags errors',
        () async {
      final client = FakeJsonHttpClient.ok(reply([
        {'type': 'text', 'text': 'done'},
      ]));

      await providerFor(client).generate(
        const LlmRequest(
          messages: [
            AgentMessage.user('go'),
            AgentMessage.assistant(
              toolCalls: [
                ToolCall(id: 'a', name: 'first_tool'),
                ToolCall(id: 'b', name: 'second_tool'),
              ],
            ),
            AgentMessage.tool(toolCallId: 'a', content: 'ok'),
            AgentMessage.tool(toolCallId: 'b', content: 'boom', isError: true),
          ],
        ),
      );

      final messages = asList(client.last.body['messages']);
      expect(messages, hasLength(3));
      final blocks = asList(asMap(messages[2])['content']);
      expect(blocks, hasLength(2));
      expect(asMap(blocks[0])['tool_use_id'], 'a');
      expect(asMap(blocks[1])['tool_use_id'], 'b');
      expect(asMap(blocks[1])['is_error'], isTrue);
    });
  });

  group('response', () {
    test('parses text, tool calls and usage', () async {
      final client = FakeJsonHttpClient.ok(reply([
        {'type': 'text', 'text': 'Let me check.'},
        {
          'type': 'tool_use',
          'id': 'toolu_1',
          'name': 'search_products',
          'input': {'query': 'fries'},
        },
      ], stopReason: 'tool_use'));

      final response = await providerFor(client).generate(firstTurn);

      expect(response.text, 'Let me check.');
      final call = response.toolCalls.single;
      expect(call.id, 'toolu_1');
      expect(call.name, 'search_products');
      expect(call.arguments, {'query': 'fries'});
      expect(response.usage!.inputTokens, 12);
      expect(response.usage!.outputTokens, 8);
    });

    test('a tool call cut off by max_tokens is an error, never acted on',
        () async {
      final client = FakeJsonHttpClient.ok(reply([
        {
          'type': 'tool_use',
          'id': 'toolu_1',
          'name': 'search_products',
          'input': {'query': 'fr'},
        },
      ], stopReason: 'max_tokens'));

      await expectLater(
        providerFor(client).generate(firstTurn),
        throwsA(
          isA<LlmProviderException>()
              .having((e) => e.message, 'message', contains('max_tokens')),
        ),
      );
    });

    test('plain text cut off by max_tokens is still returned', () async {
      final client = FakeJsonHttpClient.ok(reply([
        {'type': 'text', 'text': 'partial'},
      ], stopReason: 'max_tokens'));

      final response = await providerFor(client).generate(firstTurn);

      expect(response.text, 'partial');
    });
  });

  group('errors', () {
    test('overloaded (529) is retryable', () async {
      final client = FakeJsonHttpClient.status(529, {
        'error': {'type': 'overloaded_error', 'message': 'Overloaded'},
      });

      await expectLater(
        providerFor(client).generate(firstTurn),
        throwsA(
          isA<LlmProviderException>()
              .having((e) => e.retryable, 'retryable', isTrue),
        ),
      );
    });

    test('400 is not retryable and keeps the vendor message', () async {
      final client = FakeJsonHttpClient.status(400, {
        'error': {'message': 'messages: roles must alternate'},
      });

      await expectLater(
        providerFor(client).generate(firstTurn),
        throwsA(
          isA<LlmProviderException>()
              .having((e) => e.retryable, 'retryable', isFalse)
              .having((e) => e.message, 'message', contains('roles must alternate')),
        ),
      );
    });
  });
}
