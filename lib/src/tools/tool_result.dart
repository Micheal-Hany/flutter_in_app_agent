import 'package:meta/meta.dart';

/// The outcome of running a host-app tool.
@immutable
class ToolResult {
  const ToolResult._({
    required this.isSuccess,
    this.data,
    this.error,
    this.errorCode,
  });

  const ToolResult.success([Object? data])
      : this._(isSuccess: true, data: data);

  const ToolResult.failure(String error, {String? code})
      : this._(isSuccess: false, error: error, errorCode: code);

  final bool isSuccess;

  /// JSON-encodable payload returned to the model on success.
  final Object? data;

  final String? error;
  final String? errorCode;
}
