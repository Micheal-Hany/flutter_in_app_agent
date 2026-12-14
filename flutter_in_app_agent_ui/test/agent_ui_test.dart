import 'package:flutter/material.dart';
import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';
import 'package:flutter_in_app_agent_ui/flutter_in_app_agent_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_support.dart';

Widget app(Widget body) => MaterialApp(home: Scaffold(body: body));

Future<void> typeAndSend(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const Key('agent_input')), text);
  await tester.tap(find.byKey(const Key('agent_send')));
}

void main() {
  hostControllerTests();

  testWidgets('shows the empty state, then the conversation', (tester) async {
    final h = makeHarness([const LlmResponse.withText('hello there')], const []);
    await tester.pumpWidget(
      app(AgentChatView(controller: h.controller, broker: h.broker)),
    );
    expect(find.text('How can I help?'), findsOneWidget);

    await typeAndSend(tester, 'hi');
    await tester.pumpAndSettle();

    expect(find.text('hi'), findsOneWidget);
    expect(find.text('hello there'), findsOneWidget);
    expect(find.text('How can I help?'), findsNothing);
  });

  testWidgets('shows the approval card and runs the tool once approved',
      (tester) async {
    final h = makeHarness(
      [callTool('pay'), const LlmResponse.withText('paid')],
      [makeTool('pay', policy: const ToolPolicy.requireApproval())],
    );
    await tester.pumpWidget(
      app(AgentChatView(controller: h.controller, broker: h.broker)),
    );

    await typeAndSend(tester, 'pay');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('approval_approve')), findsOneWidget);
    expect(find.text('pay'), findsWidgets);

    await tester.tap(find.byKey(const Key('approval_approve')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('approval_approve')), findsNothing);
    expect(find.text('paid'), findsOneWidget);
    expect(
      h.controller.entries.whereType<ToolEntry>().single.status,
      ToolActivityStatus.succeeded,
    );
  });

  testWidgets('denying keeps the tool from running', (tester) async {
    final h = makeHarness(
      [callTool('pay'), const LlmResponse.withText('not paid')],
      [makeTool('pay', policy: const ToolPolicy.requireApproval())],
    );
    await tester.pumpWidget(
      app(AgentChatView(controller: h.controller, broker: h.broker)),
    );

    await typeAndSend(tester, 'pay');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const Key('approval_deny')));
    await tester.pumpAndSettle();

    expect(
      h.controller.entries.whereType<ToolEntry>().single.status,
      ToolActivityStatus.rejected,
    );
    expect(find.text('not paid'), findsOneWidget);
  });

  testWidgets('the host opens and closes the panel', (tester) async {
    final h = makeHarness([const LlmResponse.withText('yo')], const []);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => AgentHost(
          controller: h.controller,
          broker: h.broker,
          child: child!,
        ),
        home: const Scaffold(body: Text('the app')),
      ),
    );

    expect(find.text('the app'), findsOneWidget);
    expect(find.byKey(const Key('agent_panel')), findsNothing);

    await tester.tap(find.byKey(const Key('agent_open')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('agent_panel')), findsOneWidget);
    expect(find.byKey(const Key('agent_input')), findsOneWidget);

    await typeAndSend(tester, 'hey');
    await tester.pumpAndSettle();
    expect(find.text('yo'), findsOneWidget);

    await tester.tap(find.byKey(const Key('agent_close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('agent_panel')), findsNothing);
    expect(find.byKey(const Key('agent_open')), findsOneWidget);
  });

  testWidgets('strings can be replaced', (tester) async {
    final h = makeHarness(const [], const []);
    await tester.pumpWidget(
      app(
        AgentChatView(
          controller: h.controller,
          strings: const AgentChatStrings(title: 'مساعد', empty: 'اسألني'),
        ),
      ),
    );

    expect(find.text('مساعد'), findsOneWidget);
    expect(find.text('اسألني'), findsOneWidget);
  });
}

void hostControllerTests() {
  testWidgets('a host controller opens and closes the panel from code',
      (tester) async {
    final h = makeHarness(const [], const []);
    final host = AgentHostController();
    addTearDown(host.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => AgentHost(
          controller: h.controller,
          hostController: host,
          child: child!,
        ),
        home: const Scaffold(body: Text('the app')),
      ),
    );
    expect(find.byKey(const Key('agent_panel')), findsNothing);

    host.open();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('agent_panel')), findsOneWidget);

    await tester.tap(find.byKey(const Key('agent_close')));
    await tester.pumpAndSettle();
    expect(host.isOpen, isFalse);
    expect(find.byKey(const Key('agent_panel')), findsNothing);
  });
}
