import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';

import 'approval_broker.dart';

/// One row of the conversation as the user sees it.
sealed class ChatEntry {
  ChatEntry() : time = DateTime.now();

  final DateTime time;
}

final class UserEntry extends ChatEntry {
  UserEntry(this.text);

  final String text;
}

final class AssistantEntry extends ChatEntry {
  AssistantEntry(this.text, {this.isError = false});

  final String text;
  final bool isError;
}

enum ToolActivityStatus { running, succeeded, failed, rejected }

/// A tool the agent used (or was refused). Shown as a small activity row.
final class ToolEntry extends ChatEntry {
  ToolEntry({required this.callId, required this.toolName, required this.status});

  final String callId;
  final String toolName;
  ToolActivityStatus status;
}

/// What to tell the user when a request did not end with an answer.
String defaultResultMessage(AgentResult result) {
  switch (result.outcome) {
    case ExecutionOutcome.completed:
      return result.text.isEmpty ? '...' : result.text;
    case ExecutionOutcome.cancelled:
      return 'Stopped.';
    case ExecutionOutcome.budgetExceeded:
      return 'This request used up its limit, so I stopped. '
          'Try a smaller request.';
    case ExecutionOutcome.timedOut:
      return 'This took too long, so I stopped.';
    case ExecutionOutcome.loopDetected:
      return 'I got stuck repeating an action, so I stopped.';
    case ExecutionOutcome.failed:
      return 'Something went wrong. Please try again.';
  }
}

/// Holds the conversation shown by the chat view and runs requests.
///
/// Internal error details are never shown: failures map to a short message
/// from [describeResult].
class AgentController extends ChangeNotifier {
  AgentController({
    required this.agent,
    this.broker,
    String Function(AgentResult result)? describeResult,
  }) : describeResult = describeResult ?? defaultResultMessage {
    _subscription = agent.events.listen(_onEvent);
  }

  final FlutterInAppAgent agent;

  /// Cancelling declines any approval the user was still being asked about.
  final ApprovalBroker? broker;

  final String Function(AgentResult result) describeResult;

  final List<ChatEntry> _entries = <ChatEntry>[];
  late final StreamSubscription<AgentEvent> _subscription;
  CancellationToken? _token;
  String? _activeExecution;
  bool _running = false;
  bool _disposed = false;

  List<ChatEntry> get entries => List<ChatEntry>.unmodifiable(_entries);

  bool get isRunning => _running;

  Future<void> send(String text) async {
    final message = text.trim();
    if (message.isEmpty || _running) return;
    _running = true;
    final token = _token = CancellationToken();
    _entries.add(UserEntry(message));
    _notify();
    try {
      final result = await agent.run(message, cancellation: token);
      // Let queued events (tool activity) reach us before the answer.
      await Future<void>.delayed(Duration.zero);
      final failed = result.outcome != ExecutionOutcome.completed &&
          result.outcome != ExecutionOutcome.cancelled;
      _entries.add(AssistantEntry(describeResult(result), isError: failed));
    } catch (_) {
      _entries.add(
        AssistantEntry('Something went wrong. Please try again.', isError: true),
      );
    } finally {
      _running = false;
      _token = null;
      _activeExecution = null;
    }
    _notify();
  }

  /// Stops the running request and declines pending approvals.
  void cancel() {
    _token?.cancel();
    broker?.denyAll();
  }

  /// Clears the visible conversation and the agent's memory of it.
  void clear() {
    if (_running) return;
    agent.clearHistory();
    _entries.clear();
    _notify();
  }

  void _onEvent(AgentEvent event) {
    if (!_running) return;
    if (event is ExecutionStarted) _activeExecution = event.executionId;
    if (event.executionId != _activeExecution) return;
    switch (event) {
      case ToolCallStarted(:final call):
        _entries.add(
          ToolEntry(
            callId: call.id,
            toolName: call.name,
            status: ToolActivityStatus.running,
          ),
        );
      case ToolCallCompleted(:final call, :final result):
        _setToolStatus(
          call,
          result.isSuccess
              ? ToolActivityStatus.succeeded
              : ToolActivityStatus.failed,
        );
      case ToolCallRejected(:final call):
        _setToolStatus(call, ToolActivityStatus.rejected);
      default:
        return;
    }
    _notify();
  }

  void _setToolStatus(ToolCall call, ToolActivityStatus status) {
    for (var i = _entries.length - 1; i >= 0; i--) {
      final entry = _entries[i];
      if (entry is ToolEntry && entry.callId == call.id) {
        entry.status = status;
        return;
      }
    }
    _entries.add(
      ToolEntry(callId: call.id, toolName: call.name, status: status),
    );
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _token?.cancel();
    _subscription.cancel();
    super.dispose();
  }
}
