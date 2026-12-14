import 'package:meta/meta.dart';

@immutable
class JsonHttpResponse {
  const JsonHttpResponse({required this.statusCode, this.body});

  final int statusCode;

  /// The decoded JSON body, or the raw text when the server did not send JSON.
  final Object? body;

  bool get isSuccess => statusCode >= 200 && statusCode < 300;
}

/// The only network surface the providers need. The default implementation is
/// `DioJsonClient`; tests and apps with their own HTTP stack can supply
/// another. Implementations must return non-2xx responses as values, not throw.
abstract interface class JsonHttpClient {
  Future<JsonHttpResponse> postJson(
    Uri url, {
    required Map<String, String> headers,
    required Map<String, dynamic> body,
    Duration? timeout,
  });
}

/// A provider call failed. [retryable] tells the runtime whether trying again
/// can help (rate limits, server errors, network trouble) or not (bad key,
/// malformed request).
class LlmProviderException implements Exception {
  LlmProviderException(
    this.message, {
    required this.provider,
    this.statusCode,
    this.retryable = false,
    this.cause,
  });

  final String message;
  final String provider;
  final int? statusCode;
  final bool retryable;
  final Object? cause;

  @override
  String toString() => 'LlmProviderException($provider): $message';
}
