import 'package:meta/meta.dart';

/// The outcome of running a host-app tool.
@immutable
class ToolResult {
  const ToolResult._({
    required this.isSuccess,
    this.data,
    this.error,
    this.errorCode,
    this.cause,
  });

  const ToolResult.success([Object? data])
      : this._(isSuccess: true, data: data);

  /// [error] is shown to the model, so keep it free of secrets and internals.
  /// Put the underlying exception in [cause]: it reaches events and traces
  /// but is never sent to the model.
  const ToolResult.failure(String error, {String? code, Object? cause})
      : this._(isSuccess: false, error: error, errorCode: code, cause: cause);

  final bool isSuccess;

  /// JSON-encodable payload returned to the model on success.
  final Object? data;

  final String? error;
  final String? errorCode;

  /// For developers only; never sent to the model.
  final Object? cause;
}
