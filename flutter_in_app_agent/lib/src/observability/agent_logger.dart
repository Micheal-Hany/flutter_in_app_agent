import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;

import '../core/agent_event.dart';
import '../core/agent_message.dart';
import '../tools/tool_result.dart';
import 'redactor.dart';

typedef LogSink = void Function(String line);

/// Writes one redacted line per agent event.
///
/// Arguments are left out unless [includeArguments] is set, because they are
/// the most likely place for personal data.
class AgentLogger {
  AgentLogger({
    LogSink? sink,
    Redactor? redactor,
    this.includeArguments = false,
  })  : sink = sink ?? _developerLog,
        redactor = redactor ?? DefaultRedactor();

  final LogSink sink;
  final Redactor redactor;
  final bool includeArguments;

  StreamSubscription<AgentEvent>? _subscription;

  void attach(Stream<AgentEvent> events) {
    _subscription?.cancel();
    _subscription = events.listen(handle);
  }

  Future<void> detach() async {
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
  }

  void handle(AgentEvent event) => sink(format(event));

  String format(AgentEvent event) {
    final id = event.executionId;
    final body = switch (event) {
      ExecutionStarted() => 'execution started',
      LlmRequested(:final iteration) => 'model call $iteration',
      ApprovalRequested(:final call) => 'approval requested for ${call.name}'
          '${_args(call)}',
      ApprovalResolved(:final call, :final approved) =>
        'approval ${approved ? 'granted' : 'declined'} for ${call.name}',
      ToolCallStarted(:final call) => 'tool ${call.name} started${_args(call)}',
      ToolCallCompleted(:final call, :final result, :final duration) =>
        result.isSuccess
            ? 'tool ${call.name} succeeded in ${duration.inMilliseconds}ms'
            : 'tool ${call.name} failed in ${duration.inMilliseconds}ms'
                '${_failure(result)}',
      ToolCallRejected(:final call, :final rejection) =>
        'tool ${call.name} rejected (${rejection.reason.name}): '
            '${redactor.redact(rejection.message)}',
      ExecutionFinished(
        :final outcome,
        :final error,
        :final iterations,
        :final toolCalls,
        :final usage,
        :final cost,
      ) =>
        'execution ${outcome.name}: $iterations model calls, '
            '$toolCalls tool calls, ${usage.totalTokens} tokens'
            '${cost > 0 ? ' cost=${cost.toStringAsFixed(5)}' : ''}'
            '${error == null ? '' : ' error=${redactor.redact(error)}'}',
    };
    return '[$id] $body';
  }

  String _failure(ToolResult result) {
    final out = StringBuffer();
    if (result.errorCode != null) out.write(' code=${result.errorCode}');
    out.write(' error=${redactor.redact(result.error ?? '')}');
    final cause = result.cause;
    if (cause != null) out.write(' cause=${redactor.redact('$cause')}');
    return out.toString();
  }

  String _args(ToolCall call) {
    if (!includeArguments) return '';
    final redacted = redactor.redactValue(call.arguments);
    try {
      return ' args=${jsonEncode(redacted)}';
    } catch (_) {
      return ' args=$redacted';
    }
  }
}

void _developerLog(String line) =>
    developer.log(line, name: 'flutter_in_app_agent');
