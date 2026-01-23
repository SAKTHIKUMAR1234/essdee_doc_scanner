import 'dart:convert';
import 'package:essdee_scanner/services/secrets.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../config/globals.dart';

class HttpService {
  final String? _apiKey;
  final String? _apiSecret;
  static final http.Client _client = http.Client();

  Uri localUrlReplacer(String url) {
    if (Secrets.APP_ENV != 'development') {
      return Uri.parse(url);
    }

    final original = Uri.parse(url);
    final base = Uri.parse(Secrets.API_BASE_URL);

    if (base.host == 'localhost' || base.host == '127.0.0.1') {
      debugPrint(
        'WARNING: API_BASE_URL is set to localhost. '
        'Mobile devices cannot reach your computer via localhost. '
        'Use your local IP address (e.g., 192.168.1.XX) instead.',
      );
    }

    return original.replace(
      scheme: base.scheme,
      host: base.host,
      port: base.hasPort ? base.port : null,
    );
  }

  HttpService({String? apiKey, String? apiSecret})
    : _apiKey = apiKey,
      _apiSecret = apiSecret;

  Map<String, String> _getHeaders() {
    final Map<String, String> headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    if (_apiKey != null && _apiSecret != null) {
      headers['Authorization'] = 'token $_apiKey:$_apiSecret';
    }

    return headers;
  }

  Future<dynamic> get(String url, Map<String, dynamic>? queryParams) async {
    try {
      Uri uri = localUrlReplacer(url);
      if (queryParams != null) {
        uri = uri.replace(
          queryParameters: queryParams.map(
            (key, value) => MapEntry(key, value.toString()),
          ),
        );
      }

      // debugPrint('HTTP GET: $uri');
      final response = await _client.get(uri, headers: _getHeaders());
      return _processResponse(response);
    } catch (e) {
      debugPrint('HTTP GET Exception: $e');
      _showErrorSnackBar('Network error or invalid URL');
      rethrow;
    }
  }

  Future<dynamic> post(String url, Map<String, dynamic> data) async {
    try {
      final uri = localUrlReplacer(url);
      // debugPrint('HTTP POST: $uri');
      // debugPrint('Payload: ${jsonEncode(data)}');
      final response = await _client.post(
        uri,
        headers: _getHeaders(),
        body: jsonEncode(data),
      );
      return _processResponse(response);
    } catch (e) {
      debugPrint('HTTP POST Exception: $e');
      _showErrorSnackBar('Network error or invalid URL');
      rethrow;
    }
  }

  Future<dynamic> postMultipart(
    String url,
    Map<String, String> fields,
    String filePath,
    String fileName,
  ) async {
    try {
      final uri = localUrlReplacer(url);
      final request = http.MultipartRequest('POST', uri);

      request.headers.addAll(_getHeaders());
      // Remove Content-Type as it will be set automatically for multipart
      request.headers.remove('Content-Type');

      request.fields.addAll(fields);
      request.files.add(
        await http.MultipartFile.fromPath('file', filePath, filename: fileName),
      );

      final streamedResponse = await _client.send(request);
      final response = await http.Response.fromStream(streamedResponse);
      return _processResponse(response);
    } catch (e) {
      debugPrint('HTTP Multipart Exception: $e');
      _showErrorSnackBar('FileUpload failed');
      rethrow;
    }
  }

  dynamic _processResponse(http.Response response) {
    // debugPrint('HTTP Status: ${response.statusCode}');
    final dynamic body = response.body.isNotEmpty
        ? jsonDecode(response.body)
        : null;
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    } else {
      _handleFrappeError(response.statusCode, body);
      throw Exception('HTTP Error: ${response.statusCode}');
    }
  }

  void _handleFrappeError(int statusCode, dynamic body) {
    String errorMessage = 'Error: $statusCode';

    if (body != null && body is Map) {
      if (body.containsKey('message')) {
        errorMessage = body['message'].toString();
      } else if (body.containsKey('exception')) {
        errorMessage = body['exception'].toString();
      } else if (body.containsKey('_server_messages')) {
        try {
          final List messages = jsonDecode(body['_server_messages']);
          if (messages.isNotEmpty) {
            final firstMsg = messages[0];
            if (firstMsg is String) {
              final parsedMsg = jsonDecode(firstMsg);
              if (parsedMsg is Map && parsedMsg.containsKey('message')) {
                errorMessage = parsedMsg['message'].toString();
              }
            }
          }
        } catch (_) {}
      }
    }

    _showErrorSnackBar(errorMessage);
  }

  void _showErrorSnackBar(String message) {
    scaffoldMessengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
