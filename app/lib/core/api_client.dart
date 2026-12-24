import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'config.dart';

/// An error with a message that can be shown to the user.
class ApiException implements Exception {
  ApiException(this.message, {this.code = 'NETWORK', this.status = 0});

  final String message;
  final String code;
  final int status;

  @override
  String toString() => message;
}

/// Sends JSON requests to the API and unwraps the {success, data, error} envelope.
class ApiClient {
  ApiClient({http.Client? client, String? baseUrl})
      : _http = client ?? http.Client(),
        _baseUrl = (baseUrl ?? AppConfig.apiBaseUrl).replaceAll(RegExp(r'/+$'), '');

  final http.Client _http;
  final String _baseUrl;

  String? token;

  /// Called when the server says the current session is no longer valid.
  void Function(String message)? onSessionExpired;

  Future<dynamic> get(String path, [Map<String, String>? query]) => _send('GET', path, query: query);
  Future<dynamic> post(String path, [Map<String, Object?>? body]) => _send('POST', path, body: body);
  Future<dynamic> put(String path, Map<String, Object?> body) => _send('PUT', path, body: body);
  Future<dynamic> delete(String path) => _send('DELETE', path);

  Future<dynamic> _send(String method, String path,
      {Map<String, Object?>? body, Map<String, String>? query}) async {
    var uri = Uri.parse('$_baseUrl$path');
    if (query != null && query.isNotEmpty) {
      uri = uri.replace(queryParameters: query);
    }
    final request = http.Request(method, uri)..headers['Accept'] = 'application/json';
    final sentToken = token;
    if (sentToken != null) request.headers['Authorization'] = 'Bearer $sentToken';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      response = await http.Response.fromStream(
          await _http.send(request).timeout(const Duration(seconds: 20)));
    } on TimeoutException {
      throw ApiException('The server took too long to answer. Please try again.');
    } catch (_) {
      throw ApiException('Cannot reach the server. Check your internet connection.');
    }

    final Map<String, dynamic> json;
    try {
      json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw ApiException('Unexpected answer from the server (HTTP ${response.statusCode}).',
          code: 'BAD_RESPONSE', status: response.statusCode);
    }
    if (json['success'] == true) return json['data'];

    final error = (json['error'] as Map<String, dynamic>?) ?? const {};
    final exception = ApiException(
      error['message'] as String? ?? 'Request failed.',
      code: error['code'] as String? ?? 'ERROR',
      status: response.statusCode,
    );
    if (response.statusCode == 401 && sentToken != null && sentToken == token) {
      onSessionExpired?.call(exception.message);
    }
    throw exception;
  }
}
