import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'http_service.dart';

class SignalingService {
  final HttpService _http = HttpService();
  final String serverUrl;
  final String roomId;
  bool _active = false;
  final StreamController<Map<String, dynamic>> _messageController =
      StreamController<Map<String, dynamic>>.broadcast();

  SignalingService({required this.serverUrl, required this.roomId});

  Stream<Map<String, dynamic>> get messages => _messageController.stream;

  void startPolling() {
    if (_active) return;
    _active = true;
    _poll();
  }

  void stopPolling() {
    _active = false;
  }

  Future<void> sendSignal(Map<String, dynamic> signal) async {
    try {
      await _http.post(
        "$serverUrl/api/method/frappe_tools.api.doc_scanner.send_signal",
        {"room": roomId, "device": "mobile", "signal_data": signal},
      );
    } catch (e) {
      debugPrint("Error sending signal: $e");
    }
  }

  Future<void> _poll() async {
    while (_active) {
      try {
        final response = await _http.get(
          "$serverUrl/api/method/frappe_tools.api.doc_scanner.get_signal",
          {"room": roomId, "receiver": "mobile"},
        );

        if (!_active) break;

        if (response != null && response['message'] != null) {
          final List signals = response['message'].runtimeType == String
              ? jsonDecode(response['message'])
              : response['message'];
          for (var signal in signals) {
            if (!_messageController.isClosed) {
              if (signal.runtimeType == String) {
                _messageController.add(jsonDecode(signal));
              } else {
                _messageController.add(signal);
              }
            }
          }
        }
      } catch (e) {
        debugPrint("Polling error: $e");
        await Future.delayed(const Duration(seconds: 2));
      }
      await Future.delayed(const Duration(milliseconds: 200));
    }
  }

  void dispose() {
    stopPolling();
    _messageController.close();
  }
}
