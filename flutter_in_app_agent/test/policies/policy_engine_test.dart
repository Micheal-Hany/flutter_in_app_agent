import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';
import 'package:test/test.dart';

AgentTool toolWith(String name, {ToolPolicy? policy}) => AgentTool.function(
      name: name,
      description: 'test tool',
      parameters: const {'type': 'object'},
      policy: policy,
      execute: (context, arguments) async => const ToolResult.success(),
    );

PolicyContext ctx({
  String tool = 't',
  Map<String, dynamic> arguments = const {},
  bool tainted = false,
  int executions = 0,
}) =>
    PolicyContext(
      toolName: tool,
      arguments: arguments,
      executionId: 'e1',
      taintedContext: tainted,
      executionsSoFar: executions,
    );

void main() {
  group('default deny', () {
    test('a tool with no policy and no override is denied', () {
      const engine = PolicyEngine();

      final decision = engine.evaluate(toolWith('t'), ctx());

      expect(decision.isDenied, isTrue);
      expect(decision.reason, contains('no policy'));
      expect(decision.reason, contains('"t"'));
    });

    test('an override for a different tool does not apply', () {
      const engine = PolicyEngine(
        overrides: {'other': ToolPolicy.allow()},
      );

      expect(engine.evaluate(toolWith('t'), ctx()).isDenied, isTrue);
    });

    test('a bare ToolPolicy() permits nothing', () {
      const engine = PolicyEngine();

      final decision = engine.evaluate(
        toolWith('t', policy: const ToolPolicy()),
        ctx(),
      );

      expect(decision.isDenied, isTrue);
    });

    test('an agent override can supply the policy for an unpolicied tool', () {
      const engine = PolicyEngine(overrides: {'t': ToolPolicy.allow()});

      expect(engine.evaluate(toolWith('t'), ctx()).isAllowed, isTrue);
    });
  });

  group('precedence: the most restrictive policy wins', () {
    PolicyDecision decide(ToolPolicy toolPolicy, ToolPolicy agentOverride) =>
        PolicyEngine(overrides: {'t': agentOverride}).evaluate(
          toolWith('t', policy: toolPolicy),
          ctx(),
        );

    test('override tightens allow to requireApproval', () {
      final decision = decide(
        const ToolPolicy.allow(),
        const ToolPolicy.requireApproval(),
      );

      expect(decision.needsApproval, isTrue);
      expect(decision.reason, contains('agent override'));
    });

    test('override tightens allow to deny', () {
      final decision = decide(
        const ToolPolicy.allow(),
        const ToolPolicy.deny(),
      );

      expect(decision.isDenied, isTrue);
    });

    test('override cannot loosen requireApproval to allow', () {
      final decision = decide(
        const ToolPolicy.requireApproval(),
        const ToolPolicy.allow(),
      );

      expect(decision.needsApproval, isTrue);
      expect(decision.reason, contains('tool policy'));
    });

    test('override cannot loosen deny to allow', () {
      final decision = decide(
        const ToolPolicy.deny(),
        const ToolPolicy.allow(),
      );

      expect(decision.isDenied, isTrue);
    });

    test('deny beats requireApproval', () {
      final decision = decide(
        const ToolPolicy.requireApproval(),
        const ToolPolicy.deny(),
      );

      expect(decision.isDenied, isTrue);
    });
  });

  group('conditions', () {
    final checkout = toolWith(
      't',
      policy: ToolPolicy.allow(
        conditions: [
          PolicyConditions.requireApprovalWhen(
            (context) => (context.arguments['total'] as num) > 100,
          ),
        ],
      ),
    );
    const engine = PolicyEngine();

    test('stay out of the way when they do not trigger', () {
      final decision = engine.evaluate(
        checkout,
        ctx(arguments: {'total': 40}),
      );

      expect(decision.isAllowed, isTrue);
    });

    test('escalate allowed to requireApproval above a threshold', () {
      final decision = engine.evaluate(
        checkout,
        ctx(arguments: {'total': 250}),
      );

      expect(decision.needsApproval, isTrue);
      expect(decision.reason, contains('condition'));
    });

    test('a null result means no opinion', () {
      final tool = toolWith(
        't',
        policy: ToolPolicy.allow(conditions: [(context) => null]),
      );

      expect(engine.evaluate(tool, ctx()).isAllowed, isTrue);
    });

    test('cannot loosen: a condition returning allowed changes nothing', () {
      final tool = toolWith(
        't',
        policy: ToolPolicy.requireApproval(
          conditions: [(context) => ToolPermission.allowed],
        ),
      );

      expect(engine.evaluate(tool, ctx()).needsApproval, isTrue);
    });

    test('denyWhen denies', () {
      final tool = toolWith(
        't',
        policy: ToolPolicy.allow(
          conditions: [PolicyConditions.denyWhen((context) => true)],
        ),
      );

      expect(engine.evaluate(tool, ctx()).isDenied, isTrue);
    });

    test('a condition that throws fails closed', () {
      // Missing "total" makes the cast inside the condition throw.
      final decision = engine.evaluate(checkout, ctx());

      expect(decision.isDenied, isTrue);
      expect(decision.reason, contains('fail closed'));
    });

    test('conditions from the override apply too', () {
      final tool = toolWith('t', policy: const ToolPolicy.allow());
      final withOverride = PolicyEngine(
        overrides: {
          't': ToolPolicy.allow(
            conditions: [PolicyConditions.requireApprovalWhen((c) => true)],
          ),
        },
      );

      expect(withOverride.evaluate(tool, ctx()).needsApproval, isTrue);
    });
  });

  group('tainted context', () {
    final tool = toolWith(
      't',
      policy: const ToolPolicy.allow(
        conditions: [PolicyConditions.requireApprovalWhenTainted],
      ),
    );
    const engine = PolicyEngine();

    test('a clean run executes automatically', () {
      expect(engine.evaluate(tool, ctx()).isAllowed, isTrue);
    });

    test('a run that read untrusted content needs approval', () {
      final decision = engine.evaluate(tool, ctx(tainted: true));

      expect(decision.needsApproval, isTrue);
    });

    test('taint does not downgrade a denial', () {
      final denied = toolWith('t', policy: const ToolPolicy.deny());

      expect(engine.evaluate(denied, ctx(tainted: true)).isDenied, isTrue);
    });
  });

  group('execution limits', () {
    const engine = PolicyEngine();
    final checkout = toolWith(
      't',
      policy: const ToolPolicy.requireApproval(maxExecutions: 1),
    );

    test('the first execution in a request is evaluated normally', () {
      expect(engine.evaluate(checkout, ctx()).needsApproval, isTrue);
    });

    test('a second execution in the same request is denied', () {
      final decision = engine.evaluate(checkout, ctx(executions: 1));

      expect(decision.isDenied, isTrue);
      expect(decision.reason, contains('limit of 1'));
    });

    test('the tightest limit across policies applies', () {
      final tool = toolWith(
        't',
        policy: const ToolPolicy.allow(maxExecutions: 3),
      );
      const strict = PolicyEngine(
        overrides: {'t': ToolPolicy.allow(maxExecutions: 1)},
      );

      expect(strict.evaluate(tool, ctx()).isAllowed, isTrue);
      expect(strict.evaluate(tool, ctx(executions: 1)).isDenied, isTrue);
    });
  });

  group('timeouts', () {
    test('the decision carries the tightest declared timeout', () {
      final tool = toolWith(
        't',
        policy: const ToolPolicy.allow(timeout: Duration(seconds: 30)),
      );
      const engine = PolicyEngine(
        overrides: {'t': ToolPolicy.allow(timeout: Duration(seconds: 10))},
      );

      expect(
        engine.evaluate(tool, ctx()).timeout,
        const Duration(seconds: 10),
      );
    });

    test('no timeout declared means null', () {
      const engine = PolicyEngine();
      final tool = toolWith('t', policy: const ToolPolicy.allow());

      expect(engine.evaluate(tool, ctx()).timeout, isNull);
    });
  });
}
