import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:essdee_scanner/services/http_service.dart';
import 'package:essdee_scanner/services/webrtc_service.dart';
import 'package:essdee_scanner/services/signaling_service.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

enum ConnectionStatus { disconnected, connecting, connected }

class ConnectionProvider with ChangeNotifier {
  ConnectionStatus _status = ConnectionStatus.disconnected;
  String? _roomId;
  String? _serverUrl;
  WebRTCService? _webRTCService;

  // Persistent controller that doesn't close when disconnecting
  final StreamController<String> _eventController =
      StreamController<String>.broadcast();
  StreamSubscription? _rtcEventSubscription;
  StreamSubscription? _statusSubscription;

  ConnectionStatus get status => _status;
  String? get roomId => _roomId;
  String? get serverUrl => _serverUrl;

  RTCPeerConnectionState get lastState =>
      _webRTCService?.lastState ??
      RTCPeerConnectionState.RTCPeerConnectionStateNew;

  Future<void> sendData(String text) async {
    await _webRTCService?.sendData(text);
  }

  // UI listens to this stream, which stays active for the life of the Provider
  Stream<String> get events => _eventController.stream;

  void connect(String url, String roomId) async {
    if (_status == ConnectionStatus.connecting) return;

    _status = ConnectionStatus.connecting;
    _roomId = roomId;
    _serverUrl = url;
    notifyListeners();

    Timer? timeoutTimer;

    try {
      // Start a 15-second timeout for the initial connection attempt
      timeoutTimer = Timer(const Duration(seconds: 15), () {
        if (_status == ConnectionStatus.connecting) {
          debugPrint("Connection attempt timed out after 15s");
          disconnect();
        }
      });

      await HttpService().get(
        "$url/api/method/frappe_tools.api.doc_scanner.add_scanner",
        {"room": roomId},
      );

      final signaling = SignalingService(serverUrl: url, roomId: roomId);
      _webRTCService = WebRTCService(signaling);

      _rtcEventSubscription?.cancel();
      _rtcEventSubscription = _webRTCService!.dataStream.listen((data) {
        _eventController.add(data);
      });

      _statusSubscription?.cancel();
      _statusSubscription = _webRTCService!.connectionState.listen((state) {
        if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
          _status = ConnectionStatus.connected;
          timeoutTimer?.cancel();
        } else if (state ==
                RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
            state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
            state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
          timeoutTimer?.cancel();
          disconnect();
        }

        notifyListeners();
      });

      await _webRTCService!.initialize();
    } catch (e) {
      debugPrint("Connection Error: $e");
      timeoutTimer?.cancel();
      disconnect();
    }
  }

  void notifyScanComplete() {
    // debugPrint('Scan complete triggered');
  }

  void disconnect() async {
    if (_status == ConnectionStatus.disconnected) return;

    final String? lastUrl = serverUrl;
    final String? lastRoomId = roomId;

    _status = ConnectionStatus.disconnected;
    _roomId = null;
    _serverUrl = null;
    notifyListeners();

    try {
      if (lastUrl != null && lastRoomId != null) {
        await HttpService()
            .get(
              "$lastUrl/api/method/frappe_tools.api.doc_scanner.remove_scanner",
              {"room": lastRoomId},
            )
            .timeout(const Duration(seconds: 2));
      }
    } catch (e) {
      debugPrint("Disconnect Cleanup Error: $e");
    }

    _rtcEventSubscription?.cancel();
    _rtcEventSubscription = null;
    _statusSubscription?.cancel();
    _statusSubscription = null;

    _webRTCService?.dispose();
    _webRTCService = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _rtcEventSubscription?.cancel();
    _statusSubscription?.cancel();
    _eventController.close();
    super.dispose();
  }
}
