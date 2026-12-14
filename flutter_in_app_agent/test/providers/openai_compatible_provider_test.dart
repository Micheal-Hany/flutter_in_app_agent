import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';
import 'package:flutter_in_app_agent/src/providers/provider_support.dart';
import 'package:test/test.dart';

import 'fake_http_client.dart';

OpenAiCompatibleProvider providerFor(
  FakeJsonHttpClient client, {
  String baseUrl = 'https://api.openai.com/v1',
  CredentialsProvider? credentials,
  Map<String, dynamic> extraBody = const {},
}) =>
    OpenAiCompatibleProvider(
      model: 'test-model',
      credentials: credentials ?? () async => 'sk-test',
      client: client,
      baseUrl: baseUrl,
      extraBody: extraBody,
    );

Map<String, dynamic> textReply(String text) => {
      'choices': [
        {
          'message': {'role': 'assistant', 'content': text},
        },
      ],
      'usage': {'prompt_tokens': 10, 'completion_tokens': 5},
    };

Map<String, dynamic> toolReply(Object? arguments, {String id = 'call_abc'}) => {
      'choices': [
        {
          'message': {
            'role': 'assistant',
            'content': null,
            'tool_calls': [
              {
                'id': id,
                'type': 'function',
                'function': {'name': 'search_products', 'arguments': arguments},
              },
            ],
          },
        },
      ],
    };

void main() {
  group('request', () {
    test('posts to /chat/completions with a bearer token', () async {
      final client = FakeJsonHttpClient.ok(textReply('hi'));

      await providerFor(client).generate(firstTurn);

      expect(
        client.last.url.toString(),
        'https://api.openai.com/v1/chat/completions',
      );
      expect(client.last.headers['authorization'], 'Bearer sk-test');
      expect(client.last.body['model'], 'test-model');
    });

    test('sends tools in function format', () async {
      final client = FakeJsonHttpClient.ok(textReply('hi'));

      await providerFor(client).generate(firstTurn);

      final tool = asMap(asList(client.last.body['tools']).single);
      expect(tool['type'], 'function');
      final function = asMap(tool['function']);
      expect(function['name'], 'search_products');
      expect(function['parameters'], searchTool.parameters);
    });

    test('system prompt carries the untrusted-data notice', () async {
      final client = FakeJsonHttpClient.ok(textReply('hi'));

      await providerFor(client).generate(firstTurn);

      final system = asMap(asList(client.last.body['messages']).first);
      expect(system['role'], 'system');
      expect(system['content'], contains('You are a shopping assistant.'));
      expect(system['content'], contains(kUntrustedDataNotice));
    });

    test('maps a tool round trip', () async {
      final client = FakeJsonHttpClient.ok(textReply('done'));

      await providerFor(client).generate(
        const LlmRequest(messages: toolRoundTrip, tools: [searchTool]),
      );

      final messages = asList(client.last.body['messages']);
      // [0] system notice, [1] user, [2] assistant tool call, [3] tool result.
      final assistant = asMap(messages[2]);
      final call = asMap(asList(assistant['tool_calls']).single);
      expect(call['id'], 'c1');
      expect(asMap(call['function'])['arguments'], '{"query":"fries"}');

      final result = asMap(messages[3]);
      expect(result['role'], 'tool');
      expect(result['tool_call_id'], 'c1');
      expect(result['content'], '{"count":2}');
    });

    test('fetches credentials on every request', () async {
      final client = FakeJsonHttpClient([
        const JsonHttpResponse(statusCode: 200, body: {
          'choices': [
            {
              'message': {'content': 'a'},
            },
          ],
        }),
        const JsonHttpResponse(statusCode: 200, body: {
          'choices': [
            {
              'message': {'content': 'b'},
            },
          ],
        }),
      ]);
      var counter = 0;
      final provider = providerFor(
        client,
        credentials: () async => 'token-${++counter}',
      );

      await provider.generate(firstTurn);
      await provider.generate(firstTurn);

      expect(client.requests[0].headers['authorization'], 'Bearer token-1');
      expect(client.requests[1].headers['authorization'], 'Bearer token-2');
    });

    test('trims a trailing slash from baseUrl', () async {
      final client = FakeJsonHttpClient.ok(textReply('hi'));

      await providerFor(client, baseUrl: 'http://localhost:11434/v1/')
          .generate(firstTurn);

      expect(
        client.last.url.toString(),
        'http://localhost:11434/v1/chat/completions',
      );
    });

    test('extraBody is merged but cannot override core fields', () async {
      final client = FakeJsonHttpClient.ok(textReply('hi'));

      await providerFor(
        client,
        extraBody: {'temperature': 0.2, 'model': 'other-model'},
      ).generate(firstTurn);

      expect(client.last.body['temperature'], 0.2);
      expect(client.last.body['model'], 'test-model');
    });
  });

  group('response', () {
    test('parses text and usage', () async {
      final client = FakeJsonHttpClient.ok(textReply('Hello'));

      final response = await providerFor(client).generate(firstTurn);

      expect(response.text, 'Hello');
      expect(response.hasToolCalls, isFalse);
      expect(response.usage!.inputTokens, 10);
      expect(response.usage!.outputTokens, 5);
    });

    test('parses tool calls and decodes the JSON argument string', () async {
      final client = FakeJsonHttpClient.ok(toolReply('{"query":"fries"}'));

      final response = await providerFor(client).generate(firstTurn);

      final call = response.toolCalls.single;
      expect(call.id, 'call_abc');
      expect(call.name, 'search_products');
      expect(call.arguments, {'query': 'fries'});
      expect(call.argumentsError, isNull);
    });

    test('malformed argument JSON is reported, not thrown', () async {
      final client = FakeJsonHttpClient.ok(toolReply('{"query": '));

      final response = await providerFor(client).generate(firstTurn);

      final call = response.toolCalls.single;
      expect(call.arguments, isEmpty);
      expect(call.argumentsError, contains('not valid JSON'));
    });

    test('arguments that are not a JSON object are reported', () async {
      final client = FakeJsonHttpClient.ok(toolReply('[1, 2]'));

      final response = await providerFor(client).generate(firstTurn);

      expect(response.toolCalls.single.argumentsError, contains('JSON object'));
    });

    test('a response without a message is an error', () async {
      final client = FakeJsonHttpClient.ok({'choices': <Object>[]});

      expect(
        providerFor(client).generate(firstTurn),
        throwsA(isA<LlmProviderException>()),
      );
    });
  });

  group('errors', () {
    test('429 is retryable and carries the vendor message', () async {
      final client = FakeJsonHttpClient.status(429, {
        'error': {'message': 'Rate limit reached'},
      });

      await expectLater(
        providerFor(client).generate(firstTurn),
        throwsA(
          isA<LlmProviderException>()
              .having((e) => e.retryable, 'retryable', isTrue)
              .having((e) => e.statusCode, 'statusCode', 429)
              .having((e) => e.message, 'message', contains('Rate limit')),
        ),
      );
    });

    test('401 is not retryable', () async {
      final client = FakeJsonHttpClient.status(401, {
        'error': {'message': 'Invalid API key'},
      });

      await expectLater(
        providerFor(client).generate(firstTurn),
        throwsA(
          isA<LlmProviderException>()
              .having((e) => e.retryable, 'retryable', isFalse),
        ),
      );
    });

    test('transport failures become retryable provider exceptions', () async {
      final client = FakeJsonHttpClient([Exception('socket closed')]);

      await expectLater(
        providerFor(client).generate(firstTurn),
        throwsA(
          isA<LlmProviderException>()
              .having((e) => e.retryable, 'retryable', isTrue)
              .having((e) => e.message, 'message', contains('socket closed')),
        ),
      );
    });
  });
}
