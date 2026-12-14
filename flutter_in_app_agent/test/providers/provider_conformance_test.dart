import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';
import 'package:test/test.dart';

import 'fake_http_client.dart';

/// The same model intent, "call search_products(query: fries)", arrives in
/// three different vendor formats. Every adapter must normalise it to the
/// same [ToolCall] and pass the same gate.
void main() {
  final cases = <String, (LlmProvider, Map<String, dynamic>)>{
    'openai-compatible': (
      OpenAiCompatibleProvider(
        model: 'm',
        credentials: () async => 'k',
        client: FakeJsonHttpClient.ok(_openAi),
      ),
      _openAi,
    ),
    'gemini': (
      GeminiProvider(
        model: 'm',
        credentials: () async => 'k',
        client: FakeJsonHttpClient.ok(_gemini),
      ),
      _gemini,
    ),
    'anthropic': (
      AnthropicProvider(
        model: 'm',
        credentials: () async => 'k',
        client: FakeJsonHttpClient.ok(_anthropic),
      ),
      _anthropic,
    ),
  };

  final registry = ToolRegistry([
    AgentTool.function(
      name: 'search_products',
      description: 'Search products by name.',
      parameters: {
        'type': 'object',
        'properties': {
          'query': {'type': 'string'},
        },
        'required': ['query'],
      },
      policy: const ToolPolicy.allow(),
      execute: (context, arguments) async => const ToolResult.success(),
    ),
  ]);
  final gate = ToolGate(registry);

  for (final entry in cases.entries) {
    test('${entry.key} yields the same normalised tool call', () async {
      final response = await entry.value.$1.generate(firstTurn);

      expect(response.hasToolCalls, isTrue);
      final call = response.toolCalls.single;
      expect(call.name, 'search_products');
      expect(call.arguments, {'query': 'fries'});
      expect(call.id, isNotEmpty);
      expect(call.argumentsError, isNull);
      expect(gate.check(call), isA<GateAccepted>());
    });
  }

  test('all three adapters implement the same interface', () {
    for (final entry in cases.entries) {
      expect(entry.value.$1, isA<LlmProvider>(), reason: entry.key);
    }
  });
}

const Map<String, dynamic> _openAi = {
  'choices': [
    {
      'message': {
        'role': 'assistant',
        'content': null,
        'tool_calls': [
          {
            'id': 'call_1',
            'type': 'function',
            'function': {
              'name': 'search_products',
              'arguments': '{"query":"fries"}',
            },
          },
        ],
      },
    },
  ],
};

const Map<String, dynamic> _gemini = {
  'candidates': [
    {
      'content': {
        'role': 'model',
        'parts': [
          {
            'functionCall': {
              'name': 'search_products',
              'args': {'query': 'fries'},
            },
          },
        ],
      },
    },
  ],
};

const Map<String, dynamic> _anthropic = {
  'content': [
    {
      'type': 'tool_use',
      'id': 'toolu_1',
      'name': 'search_products',
      'input': {'query': 'fries'},
    },
  ],
  'stop_reason': 'tool_use',
};
