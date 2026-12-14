import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';
import 'package:test/test.dart';

import 'fake_http_client.dart';

void main() {
  test('talks to Groq with a bearer key and no unsupported fields', () async {
    final client = FakeJsonHttpClient.ok({
      'choices': [
        {
          'message': {'role': 'assistant', 'content': 'hi'},
        },
      ],
    });
    final provider = GroqProvider(
      model: 'llama-3.3-70b-versatile',
      credentials: () async => 'gsk_test',
      client: client,
    );

    final response = await provider.generate(
      const LlmRequest(messages: [AgentMessage.user('hello')]),
    );

    expect(provider.name, 'groq');
    expect(response.text, 'hi');
    expect(
      client.last.url.toString(),
      'https://api.groq.com/openai/v1/chat/completions',
    );
    expect(client.last.headers['authorization'], 'Bearer gsk_test');
    expect(client.last.body['model'], 'llama-3.3-70b-versatile');
    // Groq answers 400 to these, so the adapter must never send them.
    for (final message in asList(client.last.body['messages'])) {
      expect(asMap(message).containsKey('name'), isFalse);
    }
    expect(client.last.body.containsKey('logprobs'), isFalse);
  });

  test('the base URL can point at your own proxy', () async {
    final client = FakeJsonHttpClient.ok({
      'choices': [
        {
          'message': {'role': 'assistant', 'content': 'ok'},
        },
      ],
    });
    final provider = GroqProvider(
      model: 'm',
      credentials: () async => 'token',
      client: client,
      baseUrl: 'https://proxy.example.com/groq/',
    );

    await provider.generate(
      const LlmRequest(messages: [AgentMessage.user('hello')]),
    );

    expect(
      client.last.url.toString(),
      'https://proxy.example.com/groq/chat/completions',
    );
  });
}
