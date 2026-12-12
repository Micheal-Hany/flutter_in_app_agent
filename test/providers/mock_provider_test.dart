import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';
import 'package:test/test.dart';

void main() {
  const request = LlmRequest(messages: [AgentMessage.user('hi')]);

  test('returns scripted responses in order', () async {
    final provider = MockProvider([
      MockProvider.callTool('search_products', {'query': 'fries'}),
      const LlmResponse.withText('Done.'),
    ]);

    final first = await provider.generate(request);
    final second = await provider.generate(request);

    expect(first.toolCalls.single.name, 'search_products');
    expect(second.text, 'Done.');
    expect(provider.remaining, 0);
  });

  test('records every request it receives', () async {
    final provider = MockProvider([const LlmResponse.withText('ok')]);

    await provider.generate(request);

    expect(provider.requests, hasLength(1));
    expect(provider.requests.single.messages.single.content, 'hi');
  });

  test('fails loudly when the script runs out', () async {
    final provider = MockProvider(const []);

    expect(provider.generate(request), throwsStateError);
  });

  test('tool result messages are marked untrusted', () {
    const message = AgentMessage.tool(toolCallId: 'c1', content: '{}');

    expect(message.trusted, isFalse);
    expect(const AgentMessage.user('hi').trusted, isTrue);
  });
}
