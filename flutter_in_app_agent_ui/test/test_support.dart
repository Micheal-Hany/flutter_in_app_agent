import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';
import 'package:flutter_in_app_agent_ui/flutter_in_app_agent_ui.dart';
import 'package:flutter_test/flutter_test.dart';

const noArguments = {'type': 'object', 'properties': <String, dynamic>{}};

AgentTool makeTool(String name, {ToolPolicy? policy}) => AgentTool.function(
      name: name,
      description: '$name tool',
      parameters: noArguments,
      policy: policy,
      execute: (context, arguments) async => const ToolResult.success('ok'),
    );

LlmResponse callTool(String name) =>
    MockProvider.callTool(name, <String, dynamic>{}, id: 'c-$name');

class Harness {
  Harness(Iterable<Object> steps, List<AgentTool> tools) : broker = ApprovalBroker() {
    agent = FlutterInAppAgent(
      provider: MockProvider.withSteps(steps),
      tools: tools,
      config: const AgentConfig(retryDelay: Duration.zero),
      onApprovalRequest: broker.request,
    );
    controller = AgentController(agent: agent, broker: broker);
  }

  final ApprovalBroker broker;
  late final FlutterInAppAgent agent;
  late final AgentController controller;

  void registerTearDown() {
    addTearDown(() async {
      controller.dispose();
      broker.dispose();
      await agent.dispose();
    });
  }
}

Harness makeHarness(Iterable<Object> steps, List<AgentTool> tools) {
  final harness = Harness(steps, tools)..registerTearDown();
  return harness;
}
