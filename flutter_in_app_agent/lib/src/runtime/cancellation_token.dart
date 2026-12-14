import 'dart:async';

class CancelledException implements Exception {
  const CancelledException();

  @override
  String toString() => 'CancelledException';
}

/// Lets the caller stop a running request.
///
/// Cancelling stops the runtime from waiting on the model or a tool and from
/// starting further tool calls. Dart cannot abort work that is already in
/// flight, so a tool that has started may still finish its side effects;
/// make sensitive tools safe to interrupt (and idempotent) on the backend.
class CancellationToken {
  final Completer<void> _completer = Completer<void>();

  bool get isCancelled => _completer.isCompleted;

  Future<void> get whenCancelled => _completer.future;

  void cancel() {
    if (!_completer.isCompleted) _completer.complete();
  }

  /// Completes with [operation]'s result, or fails with [CancelledException]
  /// as soon as the token is cancelled, whichever happens first. Errors from
  /// an abandoned [operation] are swallowed.
  Future<T> guard<T>(Future<T> operation) {
    if (isCancelled) {
      operation.ignore();
      return Future<T>.error(const CancelledException());
    }
    final result = Completer<T>();
    operation.then<void>(
      (value) {
        if (!result.isCompleted) result.complete(value);
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!result.isCompleted) result.completeError(error, stackTrace);
      },
    );
    whenCancelled.then<void>((_) {
      if (!result.isCompleted) result.completeError(const CancelledException());
    });
    return result.future;
  }
}
