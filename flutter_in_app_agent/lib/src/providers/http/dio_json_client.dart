import 'package:dio/dio.dart';

import 'json_http_client.dart';

/// [JsonHttpClient] backed by Dio.
class DioJsonClient implements JsonHttpClient {
  DioJsonClient({Dio? dio}) : _dio = dio ?? Dio();

  final Dio _dio;

  @override
  Future<JsonHttpResponse> postJson(
    Uri url, {
    required Map<String, String> headers,
    required Map<String, dynamic> body,
    Duration? timeout,
  }) async {
    // Transport failures propagate as DioException; the provider layer wraps
    // them into a retryable LlmProviderException.
    final response = await _dio.postUri<Object?>(
      url,
      data: body,
      options: Options(
        headers: <String, String>{...headers, 'content-type': 'application/json'},
        responseType: ResponseType.json,
        // Receive error statuses as responses so providers can read the
        // vendor's error message instead of a generic DioException.
        validateStatus: (_) => true,
        sendTimeout: timeout,
        receiveTimeout: timeout,
      ),
    );
    return JsonHttpResponse(
      statusCode: response.statusCode ?? 0,
      body: response.data,
    );
  }
}
