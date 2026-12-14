/// Mutable bookkeeping for one request (one `run` call). Owned by the runtime;
/// the guard reads it to enforce limits.
class ExecutionState {
  ExecutionState(this.executionId) : _stopwatch = Stopwatch()..start();

  final String executionId;
  final Stopwatch _stopwatch;

  int llmCalls = 0;
  int toolCallsStarted = 0;
  int inputTokens = 0;
  int outputTokens = 0;
  double cost = 0;

  /// True once a tool that can return untrusted content has run.
  bool tainted = false;

  final Map<String, int> _perTool = <String, int>{};
  String? _lastSignature;
  int _repeatCount = 0;

  int get totalTokens => inputTokens + outputTokens;

  /// Time left before the overall execution timeout. Zero or negative once
  /// it has elapsed.
  Duration remaining(Duration limit) => limit - _stopwatch.elapsed;

  int executionsOf(String toolName) => _perTool[toolName] ?? 0;

  /// How many times in a row the most recent identical call has run.
  int repeatCountFor(String signature) =>
      signature == _lastSignature ? _repeatCount : 0;

  void recordToolCall(String toolName, String callHash) {
    toolCallsStarted++;
    _perTool[toolName] = executionsOf(toolName) + 1;
    if (callHash == _lastSignature) {
      _repeatCount++;
    } else {
      _lastSignature = callHash;
      _repeatCount = 1;
    }
  }
}
