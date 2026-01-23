import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:essdee_scanner/services/http_service.dart';
import 'package:essdee_scanner/services/webrtc_service.dart';
import 'package:essdee_scanner/services/signaling_service.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_background/flutter_background.dart';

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

  ConnectionProvider() {
    // SyncService().setSendCallback(sendData);
  }

  ConnectionStatus get status => _status;
  String? get roomId => _roomId;
  String? get serverUrl => _serverUrl;

  RTCPeerConnectionState get lastState =>
      _webRTCService?.lastState ??
      RTCPeerConnectionState.RTCPeerConnectionStateNew;

  Future<bool> sendData(String text) async {
    if (_webRTCService == null || _status != ConnectionStatus.connected)
      return false;
    return await _webRTCService!.sendData(text);
  }

  // UI listens to this stream, which stays active for the life of the Provider
  Stream<String> get events => _eventController.stream;

  void connect(String url, String roomId, {List<dynamic>? iceServers}) async {
    // Check if we're already connecting to the same room
    if (_status == ConnectionStatus.connecting &&
        _roomId == roomId &&
        _serverUrl == url)
      return;

    // Request to ignore battery optimizations for better background performance
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      if (await Permission.ignoreBatteryOptimizations.isDenied) {
        await Permission.ignoreBatteryOptimizations.request();
      }
      await _enableBackgroundMode();
    }

    _startConnection(url, roomId, iceServers: iceServers);
  }

  Future<void> _enableBackgroundMode() async {
    const androidConfig = FlutterBackgroundAndroidConfig(
      notificationTitle: "Essdee Scanner Connected",
      notificationText: "Keeping connection alive while scanning...",
      notificationImportance: AndroidNotificationImportance.normal,
      notificationIcon: AndroidResource(name: 'ic_launcher', defType: 'mipmap'),
    );
    bool success = await FlutterBackground.initialize(
      androidConfig: androidConfig,
    );
    if (success) {
      await FlutterBackground.enableBackgroundExecution();
    }
  }

  Future<void> _startConnection(
    String url,
    String roomId, {
    List<dynamic>? iceServers,
  }) async {
    _status = ConnectionStatus.connecting;
    _roomId = roomId;
    _serverUrl = url;
    notifyListeners();

    // Enable wakelock and background mode immediately to protect the connection process
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      WakelockPlus.enable();
      if (defaultTargetPlatform == TargetPlatform.android) {
        await _enableBackgroundMode();
      }
    }

    Timer? timeoutTimer;
    Timer? failureTimer;

    try {
      timeoutTimer = Timer(const Duration(seconds: 30), () {
        if (_status == ConnectionStatus.connecting) {
          debugPrint("Connection attempt timed out after 30s");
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
          if (!kIsWeb &&
              (defaultTargetPlatform == TargetPlatform.android ||
                  defaultTargetPlatform == TargetPlatform.iOS)) {
            WakelockPlus.enable();
          }
          failureTimer?.cancel();
          timeoutTimer?.cancel();

          // Trigger sync when connected
          // SyncService().processQueue();
        } else if (state ==
            RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
          failureTimer?.cancel();
          failureTimer = Timer(const Duration(seconds: 5), () {
            if (_webRTCService?.lastState ==
                RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
              debugPrint("WebRTC: Failure persisted, disconnecting");
              disconnect();
            }
          });
          debugPrint("WebRTC: transient failure detected, waiting...");
        } else if (state ==
            RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
          timeoutTimer?.cancel();
          _handleConnectionFailure();
        }

        notifyListeners();
      });

      await _webRTCService!.initialize(iceServers: iceServers);
    } catch (e) {
      debugPrint("Connection Error: $e");
      timeoutTimer?.cancel();
      disconnect();
    }
  }

  void notifyScanComplete() {
    // debugPrint('Scan complete triggered');
  }

  void _handleConnectionFailure() async {
    // If we were explicitly disconnected, don't try to reconnect
    if (_status == ConnectionStatus.disconnected) return;

    final String? room = _roomId;
    final String? url = _serverUrl;

    // Perform cleanup but maintain 'connecting' status to prevent UI jump
    _cleanup(clearParams: false, updateStatus: false);
    _status = ConnectionStatus.connecting;
    notifyListeners();

    if (room != null && url != null) {
      debugPrint("WebRTC: Connection lost.");
      disconnect();
    }
  }

  void disconnect({bool clearParams = true}) {
    _cleanup(clearParams: clearParams, updateStatus: true);
  }

  void _cleanup({required bool clearParams, required bool updateStatus}) async {
    if (_status == ConnectionStatus.disconnected && _webRTCService == null) {
      return;
    }

    // Capture resources locally to ensure we dispose the correct ones
    final capturedService = _webRTCService;
    final capturedRtcSub = _rtcEventSubscription;
    final capturedStatusSub = _statusSubscription;
    final String? lastUrl = serverUrl;
    final String? lastRoomId = roomId;

    // Clear global state immediately
    if (updateStatus) {
      _status = ConnectionStatus.disconnected;
      if (!kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)) {
        WakelockPlus.disable();
        if (defaultTargetPlatform == TargetPlatform.android) {
          FlutterBackground.disableBackgroundExecution();
        }
      }
    }

    if (clearParams) {
      _roomId = null;
      _serverUrl = null;
    }

    _webRTCService = null;
    _rtcEventSubscription = null;
    _statusSubscription = null;

    if (updateStatus) {
      notifyListeners();
    }

    // Cancel subscriptions immediately
    capturedRtcSub?.cancel();
    capturedStatusSub?.cancel();

    // Perform async cleanup using captured variables
    try {
      if (lastUrl != null && lastRoomId != null && clearParams) {
        // Only remove scanner from server if fully disconnecting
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

    if (capturedService != null) {
      debugPrint("Disposing captured WebRTC service...");
      await capturedService.dispose();
      debugPrint("Captured WebRTC service disposed.");
    }
  }

  @override
  void dispose() {
    _rtcEventSubscription?.cancel();
    _statusSubscription?.cancel();
    _eventController.close();
    super.dispose();
  }
}
