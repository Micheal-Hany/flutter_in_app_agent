import 'package:meta/meta.dart';

import 'canonical_json.dart';

/// What the user is asked to approve. Show [toolName] and [arguments] to the
/// user exactly as given: that is what will run if they say yes.
@immutable
class ApprovalRequest {
  const ApprovalRequest({
    required this.id,
    required this.executionId,
    required this.toolName,
    required this.arguments,
    required this.argumentsHash,
    required this.reason,
    required this.expiresAt,
  });

  final String id;
  final String executionId;
  final String toolName;
  final Map<String, dynamic> arguments;
  final String argumentsHash;

  /// Why approval is needed (from the policy decision).
  final String reason;

  final DateTime expiresAt;
}

/// The app's UI hook: show the request, return true to approve.
typedef ApprovalCallback = Future<bool> Function(ApprovalRequest request);

enum ApprovalVerdict {
  /// Valid, and now used up.
  approved,

  /// The user answered after the request expired.
  expired,

  /// Execution, tool or arguments differ from what was approved.
  mismatch,

  /// This approval was already consumed (or burned by a failed attempt).
  alreadyUsed,

  /// No such request was ever opened by this manager.
  unknown,
}

/// Issues approval requests and checks that an approval is still valid at the
/// moment a tool is about to run.
///
/// An approval is bound to one execution id, one tool and one exact set of
/// arguments, expires after [ttl], and can be consumed only once. Any
/// `consume` attempt uses the request up, successful or not.
class ApprovalManager {
  ApprovalManager({
    this.ttl = const Duration(minutes: 2),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Duration ttl;
  final DateTime Function() _clock;

  final Map<String, ApprovalRequest> _open = <String, ApprovalRequest>{};
  final Set<String> _spent = <String>{};
  int _counter = 0;

  ApprovalRequest open({
    required String executionId,
    required String toolName,
    required Map<String, dynamic> arguments,
    required String reason,
  }) {
    final request = ApprovalRequest(
      id: 'appr_${_clock().microsecondsSinceEpoch}_${_counter++}',
      executionId: executionId,
      toolName: toolName,
      arguments: arguments,
      argumentsHash: argumentsHash(toolName, arguments),
      reason: reason,
      expiresAt: _clock().add(ttl),
    );
    _open[request.id] = request;
    return request;
  }

  /// Verifies the approval against what is about to run. Compares with the
  /// manager's own record of the request, never with the object passed in,
  /// so a modified copy cannot widen what was approved.
  ApprovalVerdict consume(
    ApprovalRequest request, {
    required String executionId,
    required String toolName,
    required Map<String, dynamic> arguments,
  }) {
    if (_spent.contains(request.id)) return ApprovalVerdict.alreadyUsed;
    final recorded = _open.remove(request.id);
    if (recorded == null) return ApprovalVerdict.unknown;
    _spent.add(request.id);

    if (_clock().isAfter(recorded.expiresAt)) return ApprovalVerdict.expired;
    if (recorded.executionId != executionId ||
        recorded.toolName != toolName ||
        recorded.argumentsHash != argumentsHash(toolName, arguments)) {
      return ApprovalVerdict.mismatch;
    }
    return ApprovalVerdict.approved;
  }
}
