import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';

class _Pending {
  _Pending(this.request) : completer = Completer<bool>();

  final ApprovalRequest request;
  final Completer<bool> completer;
}

/// Connects the runtime's approval hook to the UI.
///
/// ```dart
/// final broker = ApprovalBroker();
/// final agent = FlutterInAppAgent(
///   ...,
///   onApprovalRequest: broker.request,
/// );
/// ```
///
/// The chat view shows [pending] and calls [resolve]. Requests queue up, and
/// anything still waiting when the broker is disposed or [denyAll] is called
/// is declined, so nothing is ever approved by accident.
class ApprovalBroker extends ChangeNotifier {
  final Queue<_Pending> _queue = Queue<_Pending>();

  /// The request the user is currently asked about.
  ApprovalRequest? get pending => _queue.isEmpty ? null : _queue.first.request;

  /// Pass this as the agent's `onApprovalRequest`.
  Future<bool> request(ApprovalRequest request) {
    final pending = _Pending(request);
    _queue.add(pending);
    notifyListeners();
    return pending.completer.future;
  }

  /// Answers the current request.
  void resolve({required bool approved}) {
    if (_queue.isEmpty) return;
    _queue.removeFirst().completer.complete(approved);
    notifyListeners();
  }

  /// Declines everything waiting, e.g. when the run was cancelled.
  void denyAll() {
    if (_queue.isEmpty) return;
    _completeAllDenied();
    notifyListeners();
  }

  void _completeAllDenied() {
    while (_queue.isNotEmpty) {
      _queue.removeFirst().completer.complete(false);
    }
  }

  @override
  void dispose() {
    _completeAllDenied();
    super.dispose();
  }
}
