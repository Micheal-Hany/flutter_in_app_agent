import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';
import 'package:flutter_in_app_agent_ui/flutter_in_app_agent_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_support.dart';

void main() {
  test('records the user message, tool activity and the answer in order',
      () async {
    final h = makeHarness(
      [callTool('search'), const LlmResponse.withText('found it')],
      [makeTool('search', policy: const ToolPolicy.allow())],
    );

    await h.controller.send('  find it ');

    final entries = h.controller.entries;
    expect(entries, hasLength(3));
    expect((entries[0] as UserEntry).text, 'find it');
    final tool = entries[1] as ToolEntry;
    expect(tool.toolName, 'search');
    expect(tool.status, ToolActivityStatus.succeeded);
    expect((entries[2] as AssistantEntry).text, 'found it');
    expect(h.controller.isRunning, isFalse);
  });

  test('a refused tool shows as rejected', () async {
    final h = makeHarness(
      [callTool('search'), const LlmResponse.withText('sorry')],
      [makeTool('search')], // no policy: denied
    );

    await h.controller.send('go');

    final tool = h.controller.entries.whereType<ToolEntry>().single;
    expect(tool.status, ToolActivityStatus.rejected);
  });

  test('a provider failure shows a generic message, not the cause', () async {
    final h = makeHarness([Exception('api key sk-secret leaked')], const []);

    await h.controller.send('go');

    final reply = h.controller.entries.last as AssistantEntry;
    expect(reply.isError, isTrue);
    expect(reply.text, 'Something went wrong. Please try again.');
  });

  test('ignores empty input and input while running', () async {
    final h = makeHarness([const LlmResponse.withText('hi')], const []);

    await h.controller.send('   ');
    expect(h.controller.entries, isEmpty);

    final first = h.controller.send('one');
    await h.controller.send('two'); // ignored: already running
    await first;

    expect(h.controller.entries.whereType<UserEntry>(), hasLength(1));
  });

  test('clear resets the conversation and the agent history', () async {
    final h = makeHarness([const LlmResponse.withText('hi')], const []);
    await h.controller.send('one');

    h.controller.clear();

    expect(h.controller.entries, isEmpty);
    expect(h.agent.history, isEmpty);
  });

  test('cancel while waiting for approval ends the run and clears the card',
      () async {
    final h = makeHarness(
      [callTool('pay'), const LlmResponse.withText('ok')],
      [makeTool('pay', policy: const ToolPolicy.requireApproval())],
    );

    final done = h.controller.send('pay now');
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(h.broker.pending, isNotNull);

    h.controller.cancel();
    await done;

    expect(h.broker.pending, isNull);
    expect(h.controller.isRunning, isFalse);
  });

  test('a custom describeResult is used', () async {
    final h = makeHarness([const LlmResponse.withText('x')], const []);
    final controller = AgentController(
      agent: h.agent,
      describeResult: (result) => 'custom ${result.outcome.name}',
    );
    addTearDown(controller.dispose);

    await controller.send('go');

    expect((controller.entries.last as AssistantEntry).text, 'custom completed');
  });
}
