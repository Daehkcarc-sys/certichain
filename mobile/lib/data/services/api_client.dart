import 'dart:convert';

import 'package:http/http.dart' as http;

import 'prefs_service.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.status});
  final String message;
  final int? status;
  @override
  String toString() => message;
}

/// Thin REST client for the FastAPI backend. The JWT is read from SharedPreferences.
class ApiClient {
  ApiClient(this._prefs);
  final PrefsService _prefs;
  final _http = http.Client();

  String get baseUrl => _prefs.serverUrl;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (_prefs.token != null) 'Authorization': 'Bearer ${_prefs.token}',
      };

  Uri _uri(String path, [Map<String, String>? query]) => Uri.parse('$baseUrl$path').replace(queryParameters: query);

  Future<dynamic> get(String path, {Map<String, String>? query}) =>
      _send(() => _http.get(_uri(path, query), headers: _headers));

  Future<dynamic> post(String path, Object? body, {Map<String, String>? query}) =>
      _send(() => _http.post(_uri(path, query), headers: _headers, body: jsonEncode(body)));

  Future<dynamic> patch(String path, Object? body) =>
      _send(() => _http.patch(_uri(path), headers: _headers, body: jsonEncode(body)));

  Future<dynamic> delete(String path) => _send(() => _http.delete(_uri(path), headers: _headers));

  Future<dynamic> _send(Future<http.Response> Function() call) async {
    http.Response r;
    try {
      r = await call().timeout(const Duration(seconds: 45));
    } catch (e) {
      throw ApiException('Serveur injoignable ($baseUrl). Vérifiez l’adresse dans les réglages. / Server unreachable.');
    }
    final text = utf8.decode(r.bodyBytes);
    final data = text.isEmpty ? null : jsonDecode(text);
    if (r.statusCode >= 400) {
      final detail = data is Map && data['detail'] != null ? data['detail'].toString() : 'HTTP ${r.statusCode}';
      throw ApiException(detail, status: r.statusCode);
    }
    return data;
  }
}
