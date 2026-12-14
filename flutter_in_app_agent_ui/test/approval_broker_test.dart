import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';
import 'package:flutter_in_app_agent_ui/flutter_in_app_agent_ui.dart';
import 'package:flutter_test/flutter_test.dart';

ApprovalRequest requestFor(String tool) => ApprovalRequest(
      id: 'id-$tool',
      executionId: 'e',
      toolName: tool,
      arguments: const {},
      argumentsHash: 'h',
      reason: 'because',
      expiresAt: DateTime(2100),
    );

void main() {
  test('resolves requests one at a time, in order', () async {
    final broker = ApprovalBroker();
    final first = broker.request(requestFor('a'));
    final second = broker.request(requestFor('b'));

    expect(broker.pending!.toolName, 'a');
    broker.resolve(approved: true);
    expect(await first, isTrue);

    expect(broker.pending!.toolName, 'b');
    broker.resolve(approved: false);
    expect(await second, isFalse);
    expect(broker.pending, isNull);
  });

  test('denyAll declines everything waiting', () async {
    final broker = ApprovalBroker();
    final first = broker.request(requestFor('a'));
    final second = broker.request(requestFor('b'));

    broker.denyAll();

    expect(await first, isFalse);
    expect(await second, isFalse);
    expect(broker.pending, isNull);
  });

  test('dispose declines what is still waiting', () async {
    final broker = ApprovalBroker();
    final pending = broker.request(requestFor('a'));

    broker.dispose();

    expect(await pending, isFalse);
  });

  test('resolve with nothing pending does nothing', () {
    final broker = ApprovalBroker();
    var notified = 0;
    broker.addListener(() => notified++);

    broker.resolve(approved: true);

    expect(notified, 0);
  });
}
