import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  ApiException(this.status, this.code);

  final int status;

  /// A stable word such as `hash_mismatch`, or an HTTP status.
  final String code;

  /// Trying again later may work: network, overload, server error.
  bool get isTemporary => status == 0 || status == 429 || status >= 500;
  bool get isDiskFull => status == 507;

  @override
  String toString() => code;
}

/// Plain HTTP is accepted on a home network only.
bool isAllowedAddress(Uri uri) {
  if (uri.host.isEmpty) return false;
  if (uri.scheme == 'https') return true;
  if (uri.scheme != 'http') return false;
  final host = uri.host;
  if (host == 'localhost' ||
      host.endsWith('.local') ||
      host.endsWith('.lan') ||
      host.endsWith('.home.arpa') ||
      (!host.contains('.') && !host.contains(':'))) {
    return true;
  }
  final p = host.split('.').map(int.tryParse).toList();
  if (p.length != 4 || p.any((n) => n == null || n < 0 || n > 255)) {
    // The colon tells an IPv6 address from a name such as fd.example.com.
    return host == '::1' ||
        (host.contains(':') &&
            (host.startsWith('fd') || host.startsWith('fe80:')));
  }
  return p[0] == 10 ||
      p[0] == 127 ||
      (p[0] == 192 && p[1] == 168) ||
      (p[0] == 172 && p[1]! >= 16 && p[1]! < 32) ||
      // Tailscale and other private overlays.
      (p[0] == 100 && p[1]! >= 64 && p[1]! < 128);
}

/// Accepts what people type: `photos.example.com`, `192.168.1.10:8080`.
Uri? parseAddress(String text) {
  var value = text.trim();
  while (value.endsWith('/')) {
    value = value.substring(0, value.length - 1);
  }
  if (value.isEmpty) return null;
  if (!value.contains('://')) {
    final guess = Uri.tryParse('http://$value');
    if (guess == null || guess.host.isEmpty) return null;
    return isAllowedAddress(guess) ? guess : Uri.parse('https://$value');
  }
  final uri = Uri.tryParse(value);
  return uri != null && uri.host.isNotEmpty ? uri : null;
}

class Api {
  Api(this.server, this.token, {http.Client? client})
    : _client = client ?? http.Client();

  final Uri server;
  final String? token;
  final http.Client _client;

  Uri url(String path, [Map<String, String>? query]) => server.replace(
    path: '${server.path}/api/v1/$path',
    queryParameters: query,
  );

  Map<String, String> get headers => {
    'Accept': 'application/json',
    if (token != null) 'Authorization': 'Bearer $token',
  };

  Future<Map<String, dynamic>> get(String path, [Map<String, String>? query]) =>
      _json('GET', path, query: query);

  Future<Map<String, dynamic>> post(String path, Object body) =>
      _json('POST', path, body: body);

  Future<Map<String, dynamic>> put(String path, Object body) =>
      _json('PUT', path, body: body);

  Future<Map<String, dynamic>> patch(String path, Object body) =>
      _json('PATCH', path, body: body);

  Future<Map<String, dynamic>> delete(String path) => _json('DELETE', path);

  Future<Map<String, dynamic>> _json(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
  }) async {
    final request = http.Request(method, url(path, query))
      ..followRedirects = false
      ..headers.addAll(headers);
    if (body != null) {
      request
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode(body);
    }
    final response = await _send(request);
    try {
      return jsonDecode(utf8.decode(response)) as Map<String, dynamic>;
    } on FormatException {
      throw ApiException(200, 'not_marawder');
    }
  }

  Future<Uint8List> download(String path) => _send(
    http.Request('GET', url(path))
      ..followRedirects = false
      ..headers.addAll(headers),
  );

  Future<void> putBytes(String path, Uint8List bytes) => _send(
    http.Request('PUT', url(path))
      ..followRedirects = false
      ..headers.addAll(headers)
      ..headers['Content-Type'] = 'application/octet-stream'
      ..bodyBytes = bytes,
  );

  Future<Uint8List> _send(http.Request request) async {
    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _client.send(request).timeout(const Duration(seconds: 60)),
      ).timeout(const Duration(minutes: 3));
    } catch (_) {
      throw ApiException(0, 'unreachable');
    }
    if (response.statusCode != 200) {
      throw ApiException(
        response.statusCode,
        errorCode(response.statusCode, response.bodyBytes),
      );
    }
    return response.bodyBytes;
  }

  void close() => _client.close();
}

String errorCode(int status, List<int> body) {
  try {
    final message = (jsonDecode(utf8.decode(body)) as Map)['message'];
    if (message is String && RegExp(r'^[a-z_]{3,40}$').hasMatch(message)) {
      return message;
    }
  } catch (_) {
    // Not our JSON: a proxy's error page, for example.
  }
  return 'http_$status';
}
