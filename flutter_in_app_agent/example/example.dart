// Runs without a network or an API key: a scripted MockProvider plays the
// model, so you can see the policy pipeline at work.
//
//   dart run example/example.dart
import 'dart:io';

import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';

Future<void> main() async {
  final cart = <String>[];

  final agent = FlutterInAppAgent(
    // In an app use GroqProvider / OpenAiCompatibleProvider / GeminiProvider /
    // AnthropicProvider with a short-lived token from your backend.
    provider: MockProvider([
      MockProvider.callTool('add_to_cart', {'productId': 'p1'}, id: 'c1'),
      MockProvider.callTool('checkout', {}, id: 'c2'),
      const LlmResponse.withText('Done: I added it and tried to check out.'),
    ]),
    config: const AgentConfig(systemPrompt: 'You are a shopping assistant.'),
    tools: [
      // Allowed: low risk, capped per request.
      AgentTool.function(
        name: 'add_to_cart',
        description: 'Adds a product to the cart.',
        parameters: const {
          'type': 'object',
          'properties': {
            'productId': {'type': 'string'},
          },
          'required': ['productId'],
        },
        policy: const ToolPolicy.allow(maxExecutions: 5),
        producesUntrustedContent: false,
        execute: (context, arguments) async {
          cart.add(arguments['productId'] as String);
          return ToolResult.success({'items': cart.length});
        },
      ),
      // Needs the user's approval. Here the "user" declines.
      AgentTool.function(
        name: 'checkout',
        description: 'Places the order.',
        parameters: const {
          'type': 'object',
          'properties': <String, dynamic>{},
        },
        policy: const ToolPolicy.requireApproval(),
        producesUntrustedContent: false,
        execute: (context, arguments) async {
          // Forward context.idempotencyKey to your backend here.
          return const ToolResult.success({'orderId': 'ORD-1'});
        },
      ),
    ],
    onApprovalRequest: (request) async {
      stdout.writeln('Approval requested for ${request.toolName}: '
          '${request.reason}');
      return false;
    },
  );

  final recorder = TraceRecorder()..attach(agent.events);

  final result = await agent.run('Add the shoes and check out');
  await Future<void>.delayed(Duration.zero); // let events reach the recorder

  stdout
    ..writeln('Outcome: ${result.outcome.name}')
    ..writeln('Reply: ${result.text}')
    ..writeln('Cart: $cart')
    ..writeln(recorder.traceFor(result.executionId)!.render());
  await recorder.detach();
  await agent.dispose();
}
