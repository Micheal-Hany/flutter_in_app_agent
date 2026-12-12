import 'dart:collection';

import '../core/agent_message.dart';
import 'llm_provider.dart';

/// A scripted [LlmProvider] for tests: no network, no API key, fully
/// deterministic. Each `generate` call returns the next scripted response and
/// records the request it received.
class MockProvider implements LlmProvider {
  MockProvider(Iterable<LlmResponse> script, {this.name = 'mock'})
      : _script = Queue<LlmResponse>.of(script);

  @override
  final String name;

  final Queue<LlmResponse> _script;

  /// Every request received, in order.
  final List<LlmRequest> requests = <LlmRequest>[];

  /// Scripted responses not yet consumed.
  int get remaining => _script.length;

  @override
  Future<LlmResponse> generate(LlmRequest request) async {
    requests.add(request);
    if (_script.isEmpty) {
      throw StateError(
        'MockProvider script exhausted: generate() was called '
        '${requests.length} times but only ${requests.length - 1} '
        'responses were scripted.',
      );
    }
    return _script.removeFirst();
  }

  /// Shorthand for a response asking for a single tool call.
  static LlmResponse callTool(
    String name,
    Map<String, dynamic> arguments, {
    String id = 'call_1',
  }) =>
      LlmResponse.withToolCalls(
        <ToolCall>[ToolCall(id: id, name: name, arguments: arguments)],
      );
}
