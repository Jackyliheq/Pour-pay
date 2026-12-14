import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_http_client.dart';

class ApiException implements Exception {
  const ApiException({
    required this.statusCode,
    required this.code,
    required this.message,
  });

  final int statusCode;
  final String code;
  final String message;

  @override
  String toString() => message;
}

class PourPayApiClient {
  PourPayApiClient({String? baseUrl, http.Client? client})
    : _baseUrl = baseUrl?.trim().isNotEmpty == true
          ? baseUrl!.trim()
          : Uri.base.scheme == 'http' || Uri.base.scheme == 'https'
          ? Uri.base.origin
          : 'http://localhost',
      _client = client ?? createApiHttpClient();

  final String _baseUrl;
  final http.Client _client;
  Future<void>? _refreshRequest;

  Future<Map<String, Object?>> get(String path) => _send('GET', path);
  String get baseUrl => _baseUrl;

  Future<Map<String, Object?>> post(
    String path, {
    Map<String, Object?> body = const {},
  }) => _send('POST', path, body: body);

  Future<Map<String, Object?>> _send(
    String method,
    String path, {
    Map<String, Object?>? body,
    bool retryAfterRefresh = true,
  }) async {
    final request = http.Request(method, Uri.parse('$_baseUrl/api/v1$path'))
      ..headers['Accept'] = 'application/json';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final streamed = await _client
        .send(request)
        .timeout(const Duration(seconds: 20));
    final response = await http.Response.fromStream(streamed);
    final decoded = response.body.isEmpty
        ? <String, Object?>{}
        : jsonDecode(response.body) as Map<String, Object?>;
    if (response.statusCode == 401 &&
        retryAfterRefresh &&
        path != '/auth/login' &&
        path != '/auth/refresh' &&
        path != '/auth/logout') {
      await _refreshSession();
      return _send(method, path, body: body, retryAfterRefresh: false);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final error = decoded['error'];
      final errorMap = error is Map<String, Object?> ? error : const {};
      throw ApiException(
        statusCode: response.statusCode,
        code: errorMap['code'] as String? ?? 'request_failed',
        message: errorMap['message'] as String? ?? 'Request failed.',
      );
    }
    return decoded;
  }

  Future<void> _refreshSession() {
    return _refreshRequest ??=
        _send(
          'POST',
          '/auth/refresh',
          retryAfterRefresh: false,
        ).then((_) {}).whenComplete(() {
          _refreshRequest = null;
        });
  }

  void close() => _client.close();
}
