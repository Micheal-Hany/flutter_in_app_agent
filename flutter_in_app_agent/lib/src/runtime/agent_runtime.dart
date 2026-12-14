import 'dart:async';
import 'dart:convert';

import '../core/agent_config.dart';
import '../core/agent_event.dart';
import '../core/agent_message.dart';
import '../context/context_provider.dart';
import '../core/agent_result.dart';
import '../policies/approval_manager.dart';
import '../policies/canonical_json.dart';
import '../policies/execution_guard.dart';
import '../policies/policy_engine.dart';
import '../policies/tool_policy.dart';
import '../providers/http/json_http_client.dart';
import '../providers/llm_provider.dart';
import '../tools/agent_tool.dart';
import '../tools/tool_context.dart';
import '../tools/tool_gate.dart';
import '../tools/tool_registry.dart';
import '../tools/tool_rejection.dart';
import '../tools/tool_result.dart';
import 'cancellation_token.dart';
import 'execution_state.dart';

int _executionCounter = 0;

String _defaultExecutionId() =>
    'exec_${DateTime.now().microsecondsSinceEpoch}_${_executionCounter++}';

/// Why the loop must stop after the current tool call.
class _Stop {
  const _Stop(this.outcome, this.reason);

  final ExecutionOutcome outcome;
  final String reason;
}

/// The agent: owns the conversation and runs the loop
///
///   user message -> model -> tool calls -> gate -> policy -> guard ->
///   approval -> execute -> results -> model -> ... -> final answer
///
/// The model only proposes. Every proposed call is checked by deterministic
/// code before anything runs, and each call gets exactly one tool message in
/// the history (a result or a rejection), so the conversation stays valid for
/// every provider whatever happens.
class FlutterInAppAgent {
  FlutterInAppAgent({
    required this.provider,
    Iterable<AgentTool> tools = const <AgentTool>[],
    Iterable<ContextProvider> contextProviders = const <ContextProvider>[],
    this.config = const AgentConfig(),
    Map<String, ToolPolicy> policyOverrides = const <String, ToolPolicy>{},
    this.onApprovalRequest,
    Map<Type, Object> services = const <Type, Object>{},
    ApprovalManager? approvalManager,
    String Function()? executionIdGenerator,
  })  : registry = ToolRegistry(<AgentTool>[
          ...tools,
          for (final provider in contextProviders) ContextTool(provider),
        ]),
        _policy = PolicyEngine(overrides: policyOverrides),
        _services = services,
        _approvals = approvalManager ?? ApprovalManager(ttl: config.approvalTtl),
        _newExecutionId = executionIdGenerator ?? _defaultExecutionId;

  final LlmProvider provider;
  final ToolRegistry registry;
  final AgentConfig config;

  /// Asked whenever policy requires approval. Without it, such calls are
  /// refused (fail closed).
  final ApprovalCallback? onApprovalRequest;

  final PolicyEngine _policy;
  final Map<Type, Object> _services;
  final ApprovalManager _approvals;
  final String Function() _newExecutionId;

  late final ToolGate _gate = ToolGate(registry);
  late final ExecutionGuard _guard = ExecutionGuard(config);

  final List<AgentMessage> _history = <AgentMessage>[];
  final StreamController<AgentEvent> _events =
      StreamController<AgentEvent>.broadcast();
  bool _busy = false;

  /// Everything the runtime does, for debugging UIs and logs.
  Stream<AgentEvent> get events => _events.stream;

  /// The conversation so far.
  List<AgentMessage> get history => List<AgentMessage>.unmodifiable(_history);

  bool get isRunning => _busy;

  void clearHistory() {
    if (_busy) {
      throw StateError('Cannot clear the history while a request is running.');
    }
    _history.clear();
  }

  Future<void> dispose() => _events.close();

  /// Runs one request. One request runs at a time; a second call while one is
  /// active throws [StateError]. Runtime problems are reported in the
  /// returned [AgentResult], not thrown.
  Future<AgentResult> run(
    String userMessage, {
    CancellationToken? cancellation,
  }) async {
    if (_busy) {
      throw StateError(
        'The agent is already running a request. Wait for it to finish or '
        'cancel it first.',
      );
    }
    _busy = true;
    try {
      return await _execute(
        userMessage,
        cancellation ?? CancellationToken(),
        ExecutionState(_newExecutionId()),
      );
    } finally {
      _busy = false;
    }
  }

  void _emit(AgentEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  Future<AgentResult> _execute(
    String userMessage,
    CancellationToken token,
    ExecutionState state,
  ) async {
    _emit(ExecutionStarted(executionId: state.executionId));
    _history.add(AgentMessage.user(userMessage));

    try {
      while (true) {
        if (token.isCancelled) {
          return _finish(
            state,
            ExecutionOutcome.cancelled,
            error: 'Cancelled by the caller.',
          );
        }
        final budget = _guard.llmBudgetExceeded(state);
        if (budget != null) {
          return _finish(
            state,
            ExecutionOutcome.budgetExceeded,
            error: budget,
          );
        }

        state.llmCalls++;
        _emit(
          LlmRequested(
            executionId: state.executionId,
            iteration: state.llmCalls,
          ),
        );
        final response = await _callProvider(
          LlmRequest(
            messages: List<AgentMessage>.of(_history),
            tools: registry.definitions,
            systemPrompt: config.systemPrompt,
          ),
          token,
          state,
        );
        _recordUsage(state, response.usage);
        _history.add(
          AgentMessage.assistant(
            content: response.text,
            toolCalls: response.toolCalls,
          ),
        );

        if (!response.hasToolCalls) {
          return _finish(
            state,
            ExecutionOutcome.completed,
            text: response.text,
          );
        }

        _Stop? stop;
        for (final call in response.toolCalls) {
          if (stop != null) {
            _reject(
              call,
              ToolRejection(
                reason: stop.outcome == ExecutionOutcome.cancelled
                    ? RejectionReason.cancelled
                    : RejectionReason.budgetExceeded,
                message: 'Not run: ${stop.reason}',
              ),
              state,
            );
            continue;
          }
          stop = await _processCall(call, token, state);
        }
        if (stop != null) {
          return _finish(state, stop.outcome, error: stop.reason);
        }
      }
    } on CancelledException {
      return _finish(
        state,
        ExecutionOutcome.cancelled,
        error: 'Cancelled by the caller.',
      );
    } on TimeoutException {
      return _finish(
        state,
        ExecutionOutcome.timedOut,
        error: 'The request exceeded the execution timeout of '
            '${config.executionTimeout}.',
      );
    } on LlmProviderException catch (error) {
      return _finish(state, ExecutionOutcome.failed, error: error.message);
    } catch (error) {
      return _finish(
        state,
        ExecutionOutcome.failed,
        error: 'Unexpected error: $error',
      );
    }
  }

  Future<LlmResponse> _callProvider(
    LlmRequest request,
    CancellationToken token,
    ExecutionState state,
  ) async {
    var attempt = 0;
    while (true) {
      final remaining = state.remaining(config.executionTimeout);
      if (remaining <= Duration.zero) throw TimeoutException(null);
      try {
        return await token.guard(
          provider.generate(request).timeout(remaining),
        );
      } on LlmProviderException catch (error) {
        if (!error.retryable || attempt >= config.providerRetries) rethrow;
        attempt++;
        await token.guard(Future<void>.delayed(config.retryDelay));
      }
    }
  }

  void _recordUsage(ExecutionState state, TokenUsage? usage) {
    if (usage == null) return;
    state.inputTokens += usage.inputTokens;
    state.outputTokens += usage.outputTokens;
    final estimator = config.costEstimator;
    if (estimator != null) state.cost += estimator(usage);
  }

  /// Handles one model-requested call and appends exactly one tool message to
  /// the history. Returns a [_Stop] when the whole request must end.
  Future<_Stop?> _processCall(
    ToolCall call,
    CancellationToken token,
    ExecutionState state,
  ) async {
    final executionId = state.executionId;

    if (token.isCancelled) {
      return _reject(
        call,
        const ToolRejection(
          reason: RejectionReason.cancelled,
          message: 'Not run: the request was cancelled.',
        ),
        state,
        stop: const _Stop(
          ExecutionOutcome.cancelled,
          'Cancelled by the caller.',
        ),
      );
    }

    // 1. Is it a registered tool with valid arguments?
    final gated = _gate.check(call);
    if (gated is GateRejected) {
      return _reject(call, gated.rejection, state);
    }
    final tool = (gated as GateAccepted).tool;
    final callHash = argumentsHash(call.name, call.arguments);

    // 2. Is it allowed by policy?
    final decision = _policy.evaluate(
      tool,
      PolicyContext(
        toolName: call.name,
        arguments: call.arguments,
        executionId: executionId,
        taintedContext: state.tainted,
        executionsSoFar: state.executionsOf(call.name),
      ),
    );
    if (decision.isDenied) {
      return _reject(
        call,
        ToolRejection(
          reason: RejectionReason.policyDenied,
          message: decision.reason,
        ),
        state,
      );
    }

    // 3. Within budget, and not a loop?
    final admission = _guard.admitToolCall(state, callHash);
    if (admission != null) {
      return _reject(
        call,
        admission,
        state,
        stop: _Stop(
          admission.reason == RejectionReason.repeatedCall
              ? ExecutionOutcome.loopDetected
              : ExecutionOutcome.budgetExceeded,
          admission.message,
        ),
      );
    }

    // 4. Approved by the user, if policy asks for it?
    if (decision.needsApproval) {
      final callback = onApprovalRequest;
      if (callback == null) {
        return _reject(
          call,
          ToolRejection(
            reason: RejectionReason.approvalUnavailable,
            message: 'Tool "${call.name}" requires the user\'s approval, but '
                'this app has no way to ask. It was not run.',
          ),
          state,
        );
      }

      final request = _approvals.open(
        executionId: executionId,
        toolName: call.name,
        arguments: call.arguments,
        reason: decision.reason,
      );
      _emit(ApprovalRequested(executionId: executionId, call: call));

      bool approved;
      try {
        approved = await token.guard(callback(request));
      } on CancelledException {
        return _reject(
          call,
          const ToolRejection(
            reason: RejectionReason.cancelled,
            message: 'Not run: the request was cancelled.',
          ),
          state,
          stop: const _Stop(
            ExecutionOutcome.cancelled,
            'Cancelled by the caller.',
          ),
        );
      } catch (_) {
        approved = false; // a failing approval UI never approves
      }
      _emit(
        ApprovalResolved(
          executionId: executionId,
          call: call,
          approved: approved,
        ),
      );

      if (!approved) {
        return _reject(
          call,
          ToolRejection(
            reason: RejectionReason.approvalDenied,
            message: 'The user declined to run "${call.name}".',
          ),
          state,
        );
      }
      final verdict = _approvals.consume(
        request,
        executionId: executionId,
        toolName: call.name,
        arguments: call.arguments,
      );
      if (verdict != ApprovalVerdict.approved) {
        return _reject(
          call,
          ToolRejection(
            reason: RejectionReason.approvalInvalid,
            message: 'The approval for "${call.name}" is no longer valid '
                '(${verdict.name}). It was not run.',
          ),
          state,
        );
      }
    }

    // 5. Run it.
    state.recordToolCall(call.name, callHash);
    _emit(ToolCallStarted(executionId: executionId, call: call));
    final stopwatch = Stopwatch()..start();
    ToolResult result;
    _Stop? stop;
    try {
      var limit = state.remaining(config.executionTimeout);
      final toolTimeout = decision.timeout;
      if (toolTimeout != null && toolTimeout < limit) limit = toolTimeout;
      final context = ToolContext(
        executionId: executionId,
        toolCallId: call.id,
        idempotencyKey: idempotencyKeyFor(executionId, callHash),
        taintedContext: state.tainted,
        services: _services,
      );
      result = await token.guard(
        tool.execute(context, call.arguments).timeout(limit),
      );
    } on CancelledException {
      result = const ToolResult.failure(
        'The request was cancelled before the tool finished.',
        code: 'cancelled',
      );
      stop = const _Stop(ExecutionOutcome.cancelled, 'Cancelled by the caller.');
    } on TimeoutException {
      if (state.remaining(config.executionTimeout) <= Duration.zero) {
        result = const ToolResult.failure(
          'The request ran out of time before the tool finished.',
          code: 'timeout',
        );
        stop = _Stop(
          ExecutionOutcome.timedOut,
          'The request exceeded the execution timeout of '
          '${config.executionTimeout}.',
        );
      } else {
        result = const ToolResult.failure(
          'The tool timed out.',
          code: 'timeout',
        );
      }
    } catch (error) {
      result = ToolResult.failure(
        'The tool failed unexpectedly.',
        code: 'exception',
        cause: error,
      );
    }
    stopwatch.stop();

    if (tool.producesUntrustedContent) state.tainted = true;
    _emit(
      ToolCallCompleted(
        executionId: executionId,
        call: call,
        result: result,
        duration: stopwatch.elapsed,
      ),
    );
    _history.add(
      AgentMessage.tool(
        toolCallId: call.id,
        content: _truncate(_encodeResult(result)),
        isError: !result.isSuccess,
      ),
    );
    return stop;
  }

  /// Records a refusal: tells the model why, as an error tool message.
  _Stop? _reject(
    ToolCall call,
    ToolRejection rejection,
    ExecutionState state, {
    _Stop? stop,
  }) {
    _emit(
      ToolCallRejected(
        executionId: state.executionId,
        call: call,
        rejection: rejection,
      ),
    );
    _history.add(
      AgentMessage.tool(
        toolCallId: call.id,
        content: jsonEncode(<String, Object>{
          'error': rejection.message,
          if (rejection.details.isNotEmpty) 'details': rejection.details,
        }),
        isError: true,
      ),
    );
    return stop;
  }

  String _encodeResult(ToolResult result) {
    if (result.isSuccess) {
      try {
        return jsonEncode(result.data);
      } catch (_) {
        return jsonEncode('${result.data}');
      }
    }
    return jsonEncode(<String, Object?>{
      'error': result.error,
      if (result.errorCode != null) 'code': result.errorCode,
    });
  }

  String _truncate(String text) {
    final max = config.toolResultMaxChars;
    if (text.length <= max) return text;
    return '${text.substring(0, max)}... '
        '[truncated ${text.length - max} characters]';
  }

  AgentResult _finish(
    ExecutionState state,
    ExecutionOutcome outcome, {
    String text = '',
    String? error,
  }) {
    final usage = TokenUsage(
      inputTokens: state.inputTokens,
      outputTokens: state.outputTokens,
    );
    _emit(
      ExecutionFinished(
        executionId: state.executionId,
        outcome: outcome,
        error: error,
        iterations: state.llmCalls,
        toolCalls: state.toolCallsStarted,
        usage: usage,
        cost: state.cost,
      ),
    );
    return AgentResult(
      executionId: state.executionId,
      outcome: outcome,
      text: text,
      error: error,
      iterations: state.llmCalls,
      toolCalls: state.toolCallsStarted,
      usage: usage,
      cost: state.cost,
    );
  }
}
