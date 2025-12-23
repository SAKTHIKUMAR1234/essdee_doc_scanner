import 'dart:async';
import 'dart:convert';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'signaling_service.dart';
import 'package:flutter/foundation.dart';

class WebRTCService {
  final SignalingService _signaling;
  RTCPeerConnection? _peerConnection;
  RTCDataChannel? _dataChannel;
  final StreamController<RTCPeerConnectionState> _connectionStateController =
      StreamController<RTCPeerConnectionState>.broadcast();
  final StreamController<String> _dataStreamController =
      StreamController<String>.broadcast();
  bool _isDisposed = false;

  WebRTCService(this._signaling);

  Stream<RTCPeerConnectionState> get connectionState =>
      _connectionStateController.stream;
  Stream<String> get dataStream => _dataStreamController.stream;

  RTCPeerConnectionState _lastState =
      RTCPeerConnectionState.RTCPeerConnectionStateNew;
  RTCPeerConnectionState get lastState => _lastState;

  Future<void> sendData(String text) async {
    if (_dataChannel == null ||
        _dataChannel!.state != RTCDataChannelState.RTCDataChannelOpen) {
      debugPrint("WebRTC: Cannot send data - Data channel not open");
      return;
    }

    // If message is small, send it directly
    if (text.length <= 16 * 1024) {
      await _dataChannel!.send(RTCDataChannelMessage(text));
      return;
    }

    // For large messages, use chunking
    await _sendInChunks(text);
  }

  Future<void> _sendInChunks(String text) async {
    const int chunkSize = 16 * 1024; // 16KB chunks
    final int totalLength = text.length;
    final String messageId = DateTime.now().millisecondsSinceEpoch.toString();

    debugPrint(
      "WebRTC: Sending large message ($totalLength bytes) in chunks...",
    );

    for (int i = 0; i < totalLength; i += chunkSize) {
      final int end = (i + chunkSize < totalLength)
          ? i + chunkSize
          : totalLength;
      final String chunk = text.substring(i, end);

      final bool isLast = end == totalLength;
      final Map<String, dynamic> packet = {
        'type': 'chunk',
        'id': messageId,
        'index': i ~/ chunkSize,
        'total': (totalLength / chunkSize).ceil(),
        'data': chunk,
        'isLast': isLast,
      };

      // Wait if buffer is getting full (threshold 1MB)
      while ((_dataChannel?.bufferedAmount ?? 0) > 1 * 1024 * 1024) {
        await Future.delayed(const Duration(milliseconds: 50));
      }

      if (_dataChannel?.state == RTCDataChannelState.RTCDataChannelOpen) {
        await _dataChannel!.send(RTCDataChannelMessage(jsonEncode(packet)));
      } else {
        debugPrint("WebRTC: Data channel closed during chunked transfer");
        break;
      }
    }
    debugPrint("WebRTC: Chunked transfer complete");
  }

  final Map<String, dynamic> _configuration = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
    ],
    'sdpSemantics': 'unified-plan',
  };

  Future<void> initialize() async {
    _peerConnection = await createPeerConnection(_configuration);

    _peerConnection!.onConnectionState = (RTCPeerConnectionState state) {
      if (_isDisposed) return;
      debugPrint('WebRTC Connection State: $state');
      _lastState = state;
      if (!_connectionStateController.isClosed) {
        _connectionStateController.add(state);
      }

      if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        _signaling.stopPolling();
      }
    };

    _peerConnection!.onIceCandidate = (RTCIceCandidate candidate) {
      if (candidate.candidate == null) return;
      _signaling.sendSignal({
        'type': 'candidate',
        'candidate': candidate.toMap(),
      });
    };

    _peerConnection!.onDataChannel = (RTCDataChannel channel) {
      debugPrint('WebRTC: Data Channel Received (${channel.label})');
      _dataChannel = channel;

      _dataChannel!.onDataChannelState = (state) {
        debugPrint('WebRTC: Data Channel State: $state');
      };

      _dataChannel!.onMessage = (RTCDataChannelMessage message) {
        if (!_dataStreamController.isClosed) {
          _dataStreamController.add(message.text);
        }
      };
    };

    _signaling.messages.listen((message) async {
      final type = message['type'];

      if (type == 'offer') {
        await _peerConnection!.setRemoteDescription(
          RTCSessionDescription(message['sdp'], message['type']),
        );
        final answer = await _peerConnection!.createAnswer();
        await _peerConnection!.setLocalDescription(answer);
        await _signaling.sendSignal({'type': 'answer', 'sdp': answer.sdp});
      } else if (type == 'answer') {
        await _peerConnection!.setRemoteDescription(
          RTCSessionDescription(message['sdp'], message['type']),
        );
      } else if (type == 'candidate') {
        final candData = message['candidate'];
        if (candData != null) {
          await _peerConnection!.addCandidate(
            RTCIceCandidate(
              candData['candidate'],
              candData['sdpMid'],
              candData['sdpMLineIndex'],
            ),
          );
        }
      }
    });

    _signaling.startPolling();
  }

  void dispose() {
    _isDisposed = true;
    _dataChannel?.close();
    _peerConnection?.close();
    _signaling.dispose();
    if (!_connectionStateController.isClosed) {
      _connectionStateController.close();
    }
    if (!_dataStreamController.isClosed) {
      _dataStreamController.close();
    }
  }
}
