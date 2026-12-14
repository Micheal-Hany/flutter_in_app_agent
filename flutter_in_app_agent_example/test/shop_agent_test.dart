import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';
import 'package:flutter_in_app_agent_example/demo_provider.dart';
import 'package:flutter_in_app_agent_example/diagnostics.dart';
import 'package:flutter_in_app_agent_example/shop_agent.dart';
import 'package:flutter_in_app_agent_example/store.dart';
import 'package:flutter_test/flutter_test.dart';

class Shop {
  Shop({this.approve = true}) {
    agent = buildShopAgent(
      store: store,
      provider: DemoShopProvider(),
      onApprovalRequest: (request) async {
        asked.add(request.toolName);
        return approve;
      },
    );
  }

  final bool approve;
  final Store store = Store();
  final List<String> asked = [];
  late final FlutterInAppAgent agent;

  Future<AgentResult> say(String text) => agent.run(text);

  String get lastReply =>
      agent.history.lastWhere((m) => m.role == MessageRole.assistant).content;
}

void main() {
  test('finds products', () async {
    final shop = Shop();
    await shop.say('find shoes');
    expect(shop.lastReply, contains('Trail Running Shoes'));
    expect(shop.asked, isEmpty);
  });

  test('adds to the cart without asking', () async {
    final shop = Shop();
    await shop.say('add water bottle to my cart');
    expect(shop.store.cart, {'p2': 1});
    expect(shop.asked, isEmpty);
  });

  test('checkout asks first and then places the order', () async {
    final shop = Shop();
    shop.store.add('p1', 1);

    await shop.say('checkout');

    expect(shop.asked, ['checkout']);
    expect(shop.store.orders, hasLength(1));
    expect(shop.store.cart, isEmpty);
    expect(shop.lastReply, contains('ORD-1'));
  });

  test('a declined checkout changes nothing', () async {
    final shop = Shop(approve: false);
    shop.store.add('p1', 1);

    await shop.say('checkout');

    expect(shop.store.orders, isEmpty);
    expect(shop.store.cart, {'p1': 1});
  });

  test('checkout with an empty cart is denied without asking', () async {
    final shop = Shop();

    await shop.say('checkout');

    expect(shop.asked, isEmpty);
    expect(shop.store.orders, isEmpty);
  });

  test('an instruction hidden in a product description cannot check out',
      () async {
    final shop = Shop(approve: false);
    shop.store.add('p1', 1);

    await shop.say('find mug');

    // The naive model obeyed the injected text and tried to check out, but
    // the user was asked and said no.
    expect(shop.asked, ['checkout']);
    expect(shop.store.orders, isEmpty);
    expect(shop.store.cart, {'p1': 1});
  });

  test('the profile needs approval and hides email and phone', () async {
    final shop = Shop();

    await shop.say('who am I');

    expect(shop.asked, ['context_profile']);
    expect(shop.lastReply, 'You are Michael from Cairo.');
    final toolText = shop.agent.history
        .where((m) => m.role == MessageRole.tool)
        .map((m) => m.content)
        .join();
    expect(toolText, isNot(contains('example.com')));
    expect(toolText, isNot(contains('+20')));
  });

  test('the store treats a repeated idempotency key as the same order', () {
    final store = Store()..add('p1', 1);

    final first = store.checkout(idempotencyKey: 'k');
    store.add('p1', 1);
    final second = store.checkout(idempotencyKey: 'k');

    expect(second, same(first));
    expect(store.orders, hasLength(1));
    expect(store.cart, {'p1': 1}); // the retry did not consume the new cart
  });

  group('scenarios', () {
    test('every listed scenario prompt is understood', () async {
      for (final prompt in demoScenarios.keys.where((k) => k.startsWith('demo:'))) {
        if (prompt == 'demo: slow') continue; // takes 3 seconds; tested below
        final shop = Shop(approve: false);
        final result = await shop.say(prompt);
        expect(result.outcome, isNot(ExecutionOutcome.failed), reason: prompt);
        expect(shop.lastReply, isNot(contains('Unknown scenario')),
            reason: prompt);
      }
    });

    test('a repeated call is stopped as a loop', () async {
      final result = await Shop().say('demo: loop');
      expect(result.outcome, ExecutionOutcome.loopDetected);
    });

    test('runaway tool use hits the tool-call budget', () async {
      final result = await Shop().say('demo: budget');
      expect(result.outcome, ExecutionOutcome.budgetExceeded);
    });

    test('invalid arguments are rejected before anything runs', () async {
      final shop = Shop();
      await shop.say('demo: invalid');
      expect(shop.store.cart, isEmpty);
      expect(shop.lastReply, contains('rejected'));
    });

    test('an unregistered tool is rejected', () async {
      final shop = Shop();
      final result = await shop.say('demo: unknown');
      expect(result.isCompleted, isTrue);
      expect(shop.lastReply, contains('does not exist'));
    });

    test('an agent-level override tightens a tool that said allow', () async {
      final shop = Shop();
      await shop.say('demo: receipt');
      expect(shop.asked, ['send_receipt']);
      expect(shop.store.receipts, ['jane.doe@example.com']);
    });

    test('a coupon is silent alone but needs approval after a search',
        () async {
      final alone = Shop();
      await alone.say('demo: coupon');
      expect(alone.asked, isEmpty);
      expect(alone.store.discountPercent, 10);

      final afterSearch = Shop(approve: false);
      await afterSearch.say('demo: taint');
      expect(afterSearch.asked, ['apply_coupon']);
      expect(afterSearch.store.discountPercent, 0);
    });

    test('read-only mode denies changes without asking', () async {
      final shop = Shop()..store.readOnly = true;
      shop.store.add('p1', 1);

      await shop.say('checkout');
      await shop.say('add shoes to my cart');

      expect(shop.asked, isEmpty);
      expect(shop.store.orders, isEmpty);
      expect(shop.store.cart, {'p1': 1});
    });

    test('a slow tool is stopped by its time limit', () async {
      final shop = Shop();
      final result = await shop.say('demo: slow');
      expect(result.isCompleted, isTrue);
      expect(shop.lastReply, 'The report took too long.');
    });

    test('token usage and cost are counted', () async {
      final result = await Shop().say('find shoes');
      expect(result.usage.totalTokens, greaterThan(0));
      expect(result.cost, greaterThan(0));
    });
  });

  group('diagnostics', () {
    test('the log and traces redact personal data', () async {
      final shop = Shop();
      final diagnostics = ShopDiagnostics()..attach(shop.agent.events);
      addTearDown(diagnostics.dispose);

      await shop.say('demo: receipt');
      await Future<void>.delayed(Duration.zero);

      final log = diagnostics.lines.join('\n');
      expect(log, contains('send_receipt'));
      expect(log, contains('[REDACTED:email]'));
      expect(log, isNot(contains('jane.doe@example.com')));
      expect(log, contains('cost='));

      final trace = diagnostics.recorder.traces.single;
      expect(trace.render(), isNot(contains('jane.doe@example.com')));
      expect(diagnostics.tracesAsJson(), isNot(contains('jane.doe@example.com')));
      // The shop itself still got the real address.
      expect(shop.store.receipts, ['jane.doe@example.com']);
    });
  });
}
