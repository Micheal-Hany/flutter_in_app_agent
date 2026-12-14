import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';
import 'package:test/test.dart';

const fastConfig = AgentConfig(retryDelay: Duration.zero);

LlmResponse readCall(String name, {Map<String, dynamic> args = const {}}) =>
    MockProvider.callTool(name, args, id: 'c1');

FlutterInAppAgent makeAgent(
  List<LlmResponse> script,
  List<ContextProvider> providers, {
  ApprovalCallback? approve,
}) =>
    FlutterInAppAgent(
      provider: MockProvider(script),
      contextProviders: providers,
      config: fastConfig,
      onApprovalRequest: approve,
    );

String toolMessage(FlutterInAppAgent agent) =>
    agent.history.firstWhere((m) => m.role == MessageRole.tool).content;

const profile = {
  'name': 'Jane',
  'plan': 'pro',
  'ssn': '123-45-6789',
  'address': {'city': 'Cairo'},
};

void main() {
  test('is exposed to the model as a context_<name> tool', () async {
    final provider = MockProvider([const LlmResponse.withText('hi')]);
    final agent = FlutterInAppAgent(
      provider: provider,
      contextProviders: [
        ContextProvider.function(
          name: 'profile',
          description: 'The signed-in user.',
          read: (context, arguments) async => profile,
        ),
      ],
      config: fastConfig,
    );

    await agent.run('hello');

    expect(provider.requests.single.tools.map((t) => t.name), [
      'context_profile',
    ]);
  });

  test('is denied by default and never reads', () async {
    var reads = 0;
    final agent = makeAgent(
      [readCall('context_profile'), const LlmResponse.withText('ok')],
      [
        ContextProvider.function(
          name: 'profile',
          description: 'd',
          read: (context, arguments) async {
            reads++;
            return profile;
          },
        ),
      ],
    );

    final result = await agent.run('who am I');

    expect(reads, 0);
    expect(result.isCompleted, isTrue);
    final message = agent.history.firstWhere((m) => m.role == MessageRole.tool);
    expect(message.isError, isTrue);
    expect(message.content, isNot(contains('Jane')));
  });

  test('an allowed provider returns its data', () async {
    final agent = makeAgent(
      [readCall('context_profile'), const LlmResponse.withText('ok')],
      [
        ContextProvider.function(
          name: 'profile',
          description: 'd',
          policy: const ToolPolicy.allow(),
          read: (context, arguments) async => profile,
        ),
      ],
    );

    await agent.run('who am I');

    expect(toolMessage(agent), contains('Jane'));
  });

  test('exposedFields drops everything else, including in lists', () async {
    final agent = makeAgent(
      [readCall('context_people'), const LlmResponse.withText('ok')],
      [
        ContextProvider.function(
          name: 'people',
          description: 'd',
          policy: const ToolPolicy.allow(),
          exposedFields: {'name', 'plan'},
          read: (context, arguments) async => [profile, profile],
        ),
      ],
    );

    await agent.run('list');

    final content = toolMessage(agent);
    expect(content, contains('Jane'));
    expect(content, isNot(contains('ssn')));
    expect(content, isNot(contains('123-45-6789')));
    expect(content, isNot(contains('Cairo')));
  });

  test('requireApproval asks the user before reading', () async {
    var reads = 0;
    final asked = <String>[];
    final agent = makeAgent(
      [readCall('context_profile'), const LlmResponse.withText('ok')],
      [
        ContextProvider.function(
          name: 'profile',
          description: 'd',
          policy: const ToolPolicy.requireApproval(),
          read: (context, arguments) async {
            reads++;
            return profile;
          },
        ),
      ],
      approve: (request) async {
        asked.add(request.toolName);
        return false;
      },
    );

    await agent.run('who am I');

    expect(asked, ['context_profile']);
    expect(reads, 0);
  });

  test('arguments are validated against the provider schema', () async {
    var reads = 0;
    final agent = makeAgent(
      [
        readCall('context_order', args: {'id': 5}),
        const LlmResponse.withText('ok'),
      ],
      [
        ContextProvider.function(
          name: 'order',
          description: 'd',
          policy: const ToolPolicy.allow(),
          parameters: const {
            'type': 'object',
            'properties': {
              'id': {'type': 'string'},
            },
            'required': ['id'],
          },
          read: (context, arguments) async {
            reads++;
            return {'id': arguments['id']};
          },
        ),
      ],
    );

    await agent.run('order');

    expect(reads, 0);
  });

  test('a failing read reports unavailable without leaking the error', () async {
    final events = <AgentEvent>[];
    final agent = makeAgent(
      [readCall('context_profile'), const LlmResponse.withText('ok')],
      [
        ContextProvider.function(
          name: 'profile',
          description: 'd',
          policy: const ToolPolicy.allow(),
          read: (context, arguments) async =>
              throw StateError('db password=hunter2'),
        ),
      ],
    );
    agent.events.listen(events.add);

    await agent.run('who am I');
    await Future<void>.delayed(Duration.zero);

    final content = toolMessage(agent);
    expect(content, contains('context_unavailable'));
    expect(content, isNot(contains('hunter2')));
    final completed = events.whereType<ToolCallCompleted>().single;
    expect('${completed.result.cause}', contains('hunter2'));
  });

  test('reading context taints the run', () async {
    ToolContext? seen;
    final agent = FlutterInAppAgent(
      provider: MockProvider([
        readCall('context_profile'),
        MockProvider.callTool('act', {}, id: 'c2'),
        const LlmResponse.withText('ok'),
      ]),
      contextProviders: [
        ContextProvider.function(
          name: 'profile',
          description: 'd',
          policy: const ToolPolicy.allow(),
          read: (context, arguments) async => profile,
        ),
      ],
      tools: [
        AgentTool.function(
          name: 'act',
          description: 'd',
          parameters: const {'type': 'object', 'properties': {}},
          policy: const ToolPolicy.allow(),
          execute: (context, arguments) async {
            seen = context;
            return const ToolResult.success();
          },
        ),
      ],
      config: fastConfig,
    );

    await agent.run('go');

    expect(seen!.taintedContext, isTrue);
  });

  test('a context name clashing with a tool is rejected at construction', () {
    expect(
      () => FlutterInAppAgent(
        provider: MockProvider([]),
        tools: [
          AgentTool.function(
            name: 'context_profile',
            description: 'd',
            parameters: const {'type': 'object', 'properties': {}},
            execute: (context, arguments) async => const ToolResult.success(),
          ),
        ],
        contextProviders: [
          ContextProvider.function(
            name: 'profile',
            description: 'd',
            read: (context, arguments) async => profile,
          ),
        ],
      ),
      throwsArgumentError,
    );
  });
}
