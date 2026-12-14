import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';
import 'package:flutter_in_app_agent/src/providers/provider_support.dart';
import 'package:test/test.dart';

import 'fake_http_client.dart';

GeminiProvider providerFor(
  FakeJsonHttpClient client, {
  String model = 'gemini-test',
}) {
  var next = 0;
  return GeminiProvider(
    model: model,
    credentials: () async => 'g-key',
    client: client,
    idGenerator: () => 'gen_${next++}',
  );
}

Map<String, dynamic> reply(List<Map<String, dynamic>> parts) => {
      'candidates': [
        {
          'content': {'role': 'model', 'parts': parts},
        },
      ],
      'usageMetadata': {'promptTokenCount': 7, 'candidatesTokenCount': 3},
    };

void main() {
  group('request', () {
    test('uses generateContent with the key in a header, not the URL',
        () async {
      final client = FakeJsonHttpClient.ok(reply([
        {'text': 'hi'},
      ]));

      await providerFor(client).generate(firstTurn);

      expect(
        client.last.url.toString(),
        'https://generativelanguage.googleapis.com/v1beta/'
        'models/gemini-test:generateContent',
      );
      expect(client.last.headers['x-goog-api-key'], 'g-key');
      expect(client.last.url.toString(), isNot(contains('g-key')));
    });

    test('accepts a model id that already has the models/ prefix', () async {
      final client = FakeJsonHttpClient.ok(reply([
        {'text': 'hi'},
      ]));

      await providerFor(client, model: 'models/gemini-test')
          .generate(firstTurn);

      expect(client.last.url.path, endsWith('/models/gemini-test:generateContent'));
    });

    test('sends the system prompt and function declarations', () async {
      final client = FakeJsonHttpClient.ok(reply([
        {'text': 'hi'},
      ]));

      await providerFor(client).generate(firstTurn);

      final instruction = asMap(client.last.body['systemInstruction']);
      final text = asMap(asList(instruction['parts']).single)['text'];
      expect(text, contains('You are a shopping assistant.'));
      expect(text, contains(kUntrustedDataNotice));

      final tools = asMap(asList(client.last.body['tools']).single);
      final declaration =
          asMap(asList(tools['functionDeclarations']).single);
      expect(declaration['name'], 'search_products');
    });

    test('strips schema keywords Gemini rejects, at every level', () async {
      final client = FakeJsonHttpClient.ok(reply([
        {'text': 'hi'},
      ]));
      const tool = ToolDefinition(
        name: 'filter_products',
        description: 'Filter.',
        parameters: {
          'type': 'object',
          'additionalProperties': false,
          'properties': {
            'filter': {
              'type': 'object',
              'additionalProperties': false,
              'properties': {
                'q': {'type': 'string'},
              },
              'required': ['q'],
            },
          },
          'required': ['filter'],
        },
      );

      await providerFor(client).generate(
        const LlmRequest(messages: [AgentMessage.user('x')], tools: [tool]),
      );

      final declaration = asMap(
        asList(
          asMap(asList(client.last.body['tools']).single)[
              'functionDeclarations'],
        ).single,
      );
      final parameters = asMap(declaration['parameters']);
      final filter = asMap(asMap(parameters['properties'])['filter']);
      expect(parameters.containsKey('additionalProperties'), isFalse);
      expect(filter.containsKey('additionalProperties'), isFalse);
      expect(parameters['required'], ['filter']);
      expect(filter['required'], ['q']);
    });

    test('round-trips the thought signature and maps tool results', () async {
      final client = FakeJsonHttpClient.ok(reply([
        {'text': 'done'},
      ]));

      await providerFor(client).generate(
        const LlmRequest(
          tools: [searchTool],
          messages: [
            AgentMessage.user('find fries'),
            AgentMessage.assistant(
              toolCalls: [
                ToolCall(
                  id: 'c1',
                  name: 'search_products',
                  arguments: {'query': 'fries'},
                  providerMetadata: {kGeminiThoughtSignature: 'sig-1'},
                ),
              ],
            ),
            AgentMessage.tool(toolCallId: 'c1', content: '{"count":2}'),
          ],
        ),
      );

      final contents = asList(client.last.body['contents']);
      final modelTurn = asMap(contents[1]);
      expect(modelTurn['role'], 'model');
      final callPart = asMap(asList(modelTurn['parts']).single);
      expect(asMap(callPart['functionCall'])['name'], 'search_products');
      expect(callPart['thoughtSignature'], 'sig-1');

      final resultTurn = asMap(contents[2]);
      expect(resultTurn['role'], 'user');
      final response = asMap(asMap(asList(resultTurn['parts']).single)['functionResponse']);
      expect(response['name'], 'search_products');
      expect(response['response'], {'count': 2});
    });

    test('groups parallel tool results into one user turn', () async {
      final client = FakeJsonHttpClient.ok(reply([
        {'text': 'done'},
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
            AgentMessage.tool(toolCallId: 'a', content: '{"ok":1}'),
            AgentMessage.tool(toolCallId: 'b', content: '{"ok":2}'),
          ],
        ),
      );

      final contents = asList(client.last.body['contents']);
      expect(contents, hasLength(3));
      final parts = asList(asMap(contents[2])['parts']);
      expect(parts, hasLength(2));
      expect(asMap(asMap(parts[0])['functionResponse'])['name'], 'first_tool');
      expect(asMap(asMap(parts[1])['functionResponse'])['name'], 'second_tool');
    });

    test('wraps non-object and error results as objects', () async {
      final client = FakeJsonHttpClient.ok(reply([
        {'text': 'done'},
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
            AgentMessage.tool(toolCallId: 'a', content: 'plain text'),
            AgentMessage.tool(toolCallId: 'b', content: 'boom', isError: true),
          ],
        ),
      );

      final parts = asList(
        asMap(asList(client.last.body['contents'])[2])['parts'],
      );
      expect(
        asMap(asMap(parts[0])['functionResponse'])['response'],
        {'result': 'plain text'},
      );
      expect(
        asMap(asMap(parts[1])['functionResponse'])['response'],
        {'error': 'boom'},
      );
    });
  });

  group('response', () {
    test('captures function calls with their thought signature', () async {
      final client = FakeJsonHttpClient.ok(reply([
        {'text': 'Checking.'},
        {
          'functionCall': {
            'name': 'search_products',
            'args': {'query': 'fries'},
          },
          'thoughtSignature': 'sig-xyz',
        },
      ]));

      final response = await providerFor(client).generate(firstTurn);

      expect(response.text, 'Checking.');
      final call = response.toolCalls.single;
      expect(call.id, 'gen_0');
      expect(call.name, 'search_products');
      expect(call.arguments, {'query': 'fries'});
      expect(call.providerMetadata, {kGeminiThoughtSignature: 'sig-xyz'});
      expect(response.usage!.inputTokens, 7);
      expect(response.usage!.outputTokens, 3);
    });

    test('skips thought summaries when collecting text', () async {
      final client = FakeJsonHttpClient.ok(reply([
        {'text': 'private reasoning', 'thought': true},
        {'text': 'Answer.'},
      ]));

      final response = await providerFor(client).generate(firstTurn);

      expect(response.text, 'Answer.');
    });

    test('no candidates is an error that mentions the block reason', () async {
      final client = FakeJsonHttpClient.ok({
        'promptFeedback': {'blockReason': 'SAFETY'},
      });

      await expectLater(
        providerFor(client).generate(firstTurn),
        throwsA(
          isA<LlmProviderException>()
              .having((e) => e.message, 'message', contains('SAFETY')),
        ),
      );
    });
  });

  group('errors', () {
    test('500 is retryable', () async {
      final client = FakeJsonHttpClient.status(500, {
        'error': {'message': 'internal'},
      });

      await expectLater(
        providerFor(client).generate(firstTurn),
        throwsA(
          isA<LlmProviderException>()
              .having((e) => e.retryable, 'retryable', isTrue),
        ),
      );
    });

    test('400 is not retryable', () async {
      final client = FakeJsonHttpClient.status(400, {
        'error': {'message': 'missing thought_signature'},
      });

      await expectLater(
        providerFor(client).generate(firstTurn),
        throwsA(
          isA<LlmProviderException>()
              .having((e) => e.retryable, 'retryable', isFalse)
              .having((e) => e.message, 'message', contains('thought_signature')),
        ),
      );
    });
  });
}
