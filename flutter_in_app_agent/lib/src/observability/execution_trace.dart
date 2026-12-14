import 'dart:convert';

import '../core/agent_event.dart';
import '../providers/llm_provider.dart';
import '../tools/tool_rejection.dart';

enum TraceToolStatus {
  awaitingApproval,
  approved,
  running,
  succeeded,
  failed,
  rejected,
}

/// One tool call as it appears in a trace. Values are already redacted by
/// the `TraceRecorder`, which is the only writer of these objects.
class TraceToolCall {
  TraceToolCall({
    required this.id,
    required this.name,
    this.arguments,
    this.status = TraceToolStatus.running,
  });

  final String id;
  final String name;

  /// Redacted arguments; null when argument recording is off.
  Object? arguments;

  TraceToolStatus status;

  /// Set once an approval was requested: `true` approved, `false` declined.
  bool? approved;

  Duration? duration;

  /// Machine code of a failed tool run (shown to the model too).
  String? errorCode;

  /// Redacted failure message that was shown to the model.
  String? error;

  /// Redacted internal cause of a failed run. Never sent to the model.
  String? internalError;

  RejectionReason? rejectionReason;

  /// Redacted explanation of a rejection.
  String? rejectionMessage;

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'name': name,
        if (arguments != null) 'arguments': arguments,
        'status': status.name,
        if (approved != null) 'approved': approved,
        if (duration != null) 'durationMs': duration!.inMilliseconds,
        if (errorCode != null) 'errorCode': errorCode,
        if (error != null) 'error': error,
        if (internalError != null) 'internalError': internalError,
        if (rejectionReason != null) 'rejectionReason': rejectionReason!.name,
        if (rejectionMessage != null) 'rejectionMessage': rejectionMessage,
      };
}

/// One model call and the tool calls it asked for.
class TraceStep {
  TraceStep({required this.iteration, required this.startedAt});

  /// 1-based model call number; 0 for events seen before any model call.
  final int iteration;
  final DateTime startedAt;
  final List<TraceToolCall> toolCalls = <TraceToolCall>[];

  Map<String, Object?> toJson() => <String, Object?>{
        'iteration': iteration,
        'startedAt': startedAt.toIso8601String(),
        'toolCalls': [for (final call in toolCalls) call.toJson()],
      };
}

/// Everything that happened during one request.
class ExecutionTrace {
  ExecutionTrace({required this.executionId, required this.startedAt});

  final String executionId;
  final DateTime startedAt;
  final List<TraceStep> steps = <TraceStep>[];

  DateTime? finishedAt;
  ExecutionOutcome? outcome;

  /// Redacted reason the run ended early.
  String? error;
  int iterations = 0;
  int toolCalls = 0;
  TokenUsage usage = const TokenUsage();
  double cost = 0;

  bool get isFinished => outcome != null;

  Duration? get duration => finishedAt?.difference(startedAt);

  Map<String, Object?> toJson() => <String, Object?>{
        'executionId': executionId,
        'startedAt': startedAt.toIso8601String(),
        if (finishedAt != null) 'finishedAt': finishedAt!.toIso8601String(),
        if (outcome != null) 'outcome': outcome!.name,
        if (error != null) 'error': error,
        'iterations': iterations,
        'toolCalls': toolCalls,
        'inputTokens': usage.inputTokens,
        'outputTokens': usage.outputTokens,
        if (cost > 0) 'cost': cost,
        'steps': [for (final step in steps) step.toJson()],
      };

  /// A readable tree, e.g. for a debug screen or a bug report.
  String render({bool ascii = false}) {
    final branch = ascii ? '+- ' : '├─ ';
    final last = ascii ? '\\- ' : '└─ ';
    final pipe = ascii ? '|  ' : '│  ';
    const blank = '   ';

    final out = StringBuffer()
      ..write('execution $executionId · ')
      ..write(outcome?.name ?? 'running')
      ..write(duration == null ? '' : ' · ${_formatDuration(duration!)}')
      ..write(' · $iterations model calls · $toolCalls tool calls')
      ..write(' · ${usage.totalTokens} tokens')
      ..write(cost > 0 ? ' · cost ${cost.toStringAsFixed(5)}' : '');
    if (error != null) out.write('\n  error: $error');

    for (var i = 0; i < steps.length; i++) {
      final step = steps[i];
      final isLastStep = i == steps.length - 1;
      out.write('\n${isLastStep ? last : branch}');
      out.write(step.iteration == 0 ? 'before first model call' : 'model call ${step.iteration}');
      final childPrefix = isLastStep ? blank : pipe;
      for (var j = 0; j < step.toolCalls.length; j++) {
        final tool = step.toolCalls[j];
        final isLastTool = j == step.toolCalls.length - 1;
        out.write('\n$childPrefix${isLastTool ? last : branch}');
        out.write(_describeTool(tool));
      }
    }
    return out.toString();
  }

  @override
  String toString() => render();
}

String _describeTool(TraceToolCall tool) {
  final parts = StringBuffer(tool.name)..write(' [${tool.status.name}');
  if (tool.duration != null) parts.write(' ${_formatDuration(tool.duration!)}');
  parts.write(']');
  if (tool.rejectionReason != null) {
    parts.write(' ${tool.rejectionReason!.name}');
    if (tool.rejectionMessage != null) parts.write(': ${tool.rejectionMessage}');
  }
  if (tool.errorCode != null) parts.write(' code=${tool.errorCode}');
  if (tool.error != null) parts.write(' error=${tool.error}');
  if (tool.internalError != null) parts.write(' cause=${tool.internalError}');
  if (tool.arguments != null) {
    parts.write(' args=${_safeEncode(tool.arguments)}');
  }
  return parts.toString();
}

String _safeEncode(Object? value) {
  try {
    return jsonEncode(value);
  } catch (_) {
    return '$value';
  }
}

String _formatDuration(Duration duration) {
  if (duration.inMilliseconds < 1000) return '${duration.inMilliseconds}ms';
  return '${(duration.inMilliseconds / 1000).toStringAsFixed(1)}s';
}
