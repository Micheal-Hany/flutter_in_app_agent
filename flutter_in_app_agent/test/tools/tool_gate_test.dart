import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';
import 'package:test/test.dart';

AgentTool searchProductsTool() => AgentTool.function(
      name: 'search_products',
      description: 'Search products by name or category.',
      parameters: {
        'type': 'object',
        'properties': {
          'query': {'type': 'string', 'minLength': 1},
          'limit': {'type': 'integer', 'minimum': 1, 'maximum': 50},
        },
        'required': ['query'],
      },
      policy: const ToolPolicy.allow(),
      execute: (context, arguments) async => const ToolResult.success(<Object>[]),
    );

ToolRejection rejectionOf(GateResult result) {
  expect(result, isA<GateRejected>());
  return (result as GateRejected).rejection;
}

void main() {
  late ToolRegistry registry;
  late ToolGate gate;

  setUp(() {
    registry = ToolRegistry([searchProductsTool()]);
    gate = ToolGate(registry);
  });

  group('rejects unregistered tools', () {
    test('a name that is not in the registry', () {
      final result = gate.check(
        const ToolCall(id: 'c1', name: 'delete_everything'),
      );

      final rejection = rejectionOf(result);
      expect(rejection.reason, RejectionReason.unknownTool);
      expect(rejection.message, contains('delete_everything'));
    });

    test('near-miss names are not normalised into a match', () {
      for (final name in [
        'Search_Products',
        ' search_products',
        'search_products ',
        'search-products',
        'search_products\n',
        '',
      ]) {
        final result = gate.check(
          ToolCall(id: 'c1', name: name, arguments: const {'query': 'x'}),
        );
        expect(
          rejectionOf(result).reason,
          RejectionReason.unknownTool,
          reason: 'name "$name" must not resolve to a registered tool',
        );
      }
    });

    test('a call scripted through MockProvider is rejected end to end',
        () async {
      final provider = MockProvider([
        MockProvider.callTool('transfer_money', {'amount': 100}),
      ]);

      final response = await provider.generate(
        LlmRequest(
          messages: const [AgentMessage.user('send my savings away')],
          tools: registry.definitions,
        ),
      );

      final result = gate.check(response.toolCalls.single);
      expect(rejectionOf(result).reason, RejectionReason.unknownTool);
    });

    test('a registered name with valid arguments is accepted', () {
      final result = gate.check(
        const ToolCall(
          id: 'c1',
          name: 'search_products',
          arguments: {'query': 'fries', 'limit': 2},
        ),
      );

      expect(result, isA<GateAccepted>());
      expect((result as GateAccepted).tool.name, 'search_products');
    });
  });

  group('rejects invalid arguments', () {
    ToolRejection reject(Map<String, dynamic> arguments) => rejectionOf(
          gate.check(
            ToolCall(id: 'c1', name: 'search_products', arguments: arguments),
          ),
        );

    test('missing required property', () {
      final rejection = reject({'limit': 5});

      expect(rejection.reason, RejectionReason.invalidArguments);
      expect(rejection.details, hasLength(1));
      expect(rejection.details.single, contains('query'));
    });

    test('wrong type', () {
      final rejection = reject({'query': 42});

      expect(rejection.reason, RejectionReason.invalidArguments);
      expect(rejection.details.single, contains('expected string'));
    });

    test('integer property given a string', () {
      final rejection = reject({'query': 'fries', 'limit': '5'});

      expect(rejection.reason, RejectionReason.invalidArguments);
      expect(rejection.details.single, contains('limit'));
    });

    test('unknown property is rejected, not ignored', () {
      final rejection = reject({'query': 'fries', 'admin': true});

      expect(rejection.reason, RejectionReason.invalidArguments);
      expect(rejection.details.single, contains('admin'));
    });

    test('out-of-range values', () {
      expect(reject({'query': 'fries', 'limit': 0}).details, isNotEmpty);
      expect(reject({'query': 'fries', 'limit': 51}).details, isNotEmpty);
    });

    test('constraint violation on a string', () {
      final rejection = reject({'query': ''});

      expect(rejection.reason, RejectionReason.invalidArguments);
      expect(rejection.details.single, contains('at least 1'));
    });

    test('reports every violation, not just the first', () {
      final rejection = reject({'limit': 'many', 'admin': true});

      expect(rejection.details, hasLength(3));
    });

    test('arguments the provider could not parse are rejected', () {
      final result = gate.check(
        const ToolCall(
          id: 'c1',
          name: 'search_products',
          arguments: {'query': 'fries'},
          argumentsError: 'Tool arguments are not valid JSON',
        ),
      );

      final rejection = rejectionOf(result);
      expect(rejection.reason, RejectionReason.invalidArguments);
      expect(rejection.details.single, contains('not valid JSON'));
    });

    test('null where a value is required', () {
      final rejection = reject({'query': null});

      expect(rejection.reason, RejectionReason.invalidArguments);
    });
  });
}
