// CORE PURE-DART API CLIENT BOILERPLATE
import 'dart:convert';
import 'dart:io';

class ApiClient {
  final String baseUrl;
  String? bearerToken;
  final Map<String, String> defaultHeaders;
  final HttpClient _client = HttpClient();

  ApiClient({
    this.baseUrl = 'https://petstore.swagger.io/v2',
    this.bearerToken,
    this.defaultHeaders = const {},
  });

  Future<dynamic> request(
    String method,
    String path, {
    Map<String, dynamic>? queryParams,
    dynamic body,
  }) async {
    var uri = Uri.parse('$baseUrl$path');
    if (queryParams != null && queryParams.isNotEmpty) {
      final cleanParams = <String, String>{};
      queryParams.forEach((k, v) {
        if (v != null) {
          cleanParams[k] = v is List ? v.join(',') : v.toString();
        }
      });
      uri = uri.replace(
        queryParameters: {...uri.queryParameters, ...cleanParams},
      );
    }

    final request = await _client.openUrl(method, uri);
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    defaultHeaders.forEach((k, v) => request.headers.set(k, v));

    if (bearerToken != null && bearerToken!.isNotEmpty) {
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer $bearerToken',
      );
    }
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
    }

    final response = await request.close();
    final responseBody = await response.transform(utf8.decoder).join();
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return responseBody.isNotEmpty ? jsonDecode(responseBody) : null;
    }
    throw HttpException('HTTP ${response.statusCode}: $responseBody', uri: uri);
  }

  void close() => _client.close();
}
