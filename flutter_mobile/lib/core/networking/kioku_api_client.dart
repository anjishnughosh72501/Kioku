/// Lightweight authenticated HTTP client built on `dart:io` `HttpClient`
/// (zero extra third-party networking dependencies required).
///
/// Used exclusively for metadata, auth, friendship coordination, and signalling.
/// Never transmits media bytes.
library;

import 'dart:convert';
import 'dart:io';

import '../errors/app_exceptions.dart';
import 'kioku_api_config.dart';

typedef SessionTokenReader = Future<String?> Function();

class KiokuApiClient {
  final SessionTokenReader _readToken;
  final Duration timeout;

  const KiokuApiClient({
    required SessionTokenReader readToken,
    this.timeout = const Duration(seconds: 15),
  }) : _readToken = readToken;

  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, String>? query,
  }) =>
      _send('GET', path, query: query);

  Future<Map<String, dynamic>> postJson(
    String path, {
    Map<String, dynamic>? body,
  }) =>
      _send('POST', path, body: body);

  Future<Map<String, dynamic>> deleteJson(String path) => _send('DELETE', path);

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    if (!KiokuApiConfig.isConfigured) {
      throw const NetworkUnavailableException(
        'Kioku coordination server is not configured (KIOKU_API_URL missing).',
      );
    }

    final uri = KiokuApiConfig.endpoint(path, query);
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.openUrl(method, uri).timeout(timeout);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final token = await _readToken();
      if (token != null && token.isNotEmpty) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body));
      }

      final response = await request.close().timeout(timeout);
      final raw = await response.transform(utf8.decoder).join().timeout(timeout);
      final decoded = raw.isNotEmpty
          ? (jsonDecode(raw) as Map<String, dynamic>)
          : <String, dynamic>{};

      if (response.statusCode == 401 || response.statusCode == 403) {
        final msg = (decoded['error'] as Map<String, dynamic>?)?['message'] as String? ??
            'Permission denied.';
        throw PermissionDeniedException(msg);
      }
      if (response.statusCode >= 400) {
        final msg = (decoded['error'] as Map<String, dynamic>?)?['message'] as String? ??
            'Request failed with HTTP ${response.statusCode}.';
        throw NetworkUnavailableException(msg);
      }
      return decoded;
    } on SocketException catch (e) {
      throw NetworkUnavailableException('Unable to reach Kioku server.', e);
    } on HttpException catch (e) {
      throw NetworkUnavailableException('HTTP error communicating with Kioku server.', e);
    } finally {
      client.close(force: false);
    }
  }
}
