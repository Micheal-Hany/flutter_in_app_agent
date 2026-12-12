import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';
import 'package:test/test.dart';

AgentTool tool(
  String name, {
  Map<String, dynamic> parameters = const {'type': 'object'},
}) =>
    AgentTool.function(
      name: name,
      description: 'test tool',
      parameters: parameters,
      execute: (context, arguments) async => const ToolResult.success(),
    );

void main() {
  test('rejects a duplicate tool name', () {
    final registry = ToolRegistry([tool('a')]);

    expect(() => registry.register(tool('a')), throwsArgumentError);
  });

  test('rejects malformed tool names', () {
    for (final name in ['', 'has space', '1starts_with_digit', 'a' * 65]) {
      expect(
        () => ToolRegistry([tool(name)]),
        throwsArgumentError,
        reason: '"$name" is not a valid tool name',
      );
    }
  });

  test('rejects a parameter schema that is not an object schema', () {
    expect(
      () => ToolRegistry([
        tool('a', parameters: const {'type': 'string'})
      ]),
      throwsArgumentError,
    );
  });

  test('exposes definitions for the provider', () {
    final registry = ToolRegistry([tool('a'), tool('b')]);

    expect(registry.definitions.map((d) => d.name), ['a', 'b']);
  });

  test('a tool without any policy has none declared', () {
    expect(tool('a').policy, isNull);
  });
}
