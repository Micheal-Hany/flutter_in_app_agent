// Minimal wiring of the assistant into a Flutter app.
//
// For a complete app with tools, policies, a live log and several model
// providers, see the example project in the repository.
import 'package:flutter/material.dart';
import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';
import 'package:flutter_in_app_agent_ui/flutter_in_app_agent_ui.dart';

void main() => runApp(const MyApp());

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  // Connects the runtime's approval hook to the chat UI.
  final ApprovalBroker broker = ApprovalBroker();
  late final FlutterInAppAgent agent = FlutterInAppAgent(
    provider: MockProvider([const LlmResponse.withText('Hello from the agent!')]),
    onApprovalRequest: broker.request,
  );
  late final AgentController controller =
      AgentController(agent: agent, broker: broker);

  @override
  void dispose() {
    controller.dispose();
    broker.dispose();
    agent.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      // A floating assistant button over every screen.
      builder: (context, child) => AgentHost(
        controller: controller,
        broker: broker,
        child: child!,
      ),
      home: const Scaffold(body: Center(child: Text('Your app'))),
    );
  }
}
