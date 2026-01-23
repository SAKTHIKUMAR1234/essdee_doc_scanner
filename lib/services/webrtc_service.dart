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
  final List<RTCIceCandidate> _candidateQueue = [];
  bool _remoteDescriptionSet = false;

  WebRTCService(this._signaling);

  Stream<RTCPeerConnectionState> get connectionState =>
      _connectionStateController.stream;
  Stream<String> get dataStream => _dataStreamController.stream;

  RTCPeerConnectionState _lastState =
      RTCPeerConnectionState.RTCPeerConnectionStateNew;
  RTCPeerConnectionState get lastState => _lastState;

  Future<bool> sendData(String text) async {
    if (_dataChannel == null ||
        _dataChannel!.state != RTCDataChannelState.RTCDataChannelOpen) {
      debugPrint("WebRTC: Cannot send data - Data channel not open");
      return false;
    }

    // If message is small, send it directly
    if (text.length <= 16 * 1024) {
      try {
        await _dataChannel!.send(RTCDataChannelMessage(text));
        return true;
      } catch (e) {
        debugPrint("WebRTC: Error sending data: $e");
        return false;
      }
    }

    // For large messages, use chunking
    return await _sendInChunks(text);
  }

  Future<bool> _sendInChunks(String text) async {
    const int chunkSize = 16 * 1024; // 16KB chunks
    final int totalLength = text.length;
    final String messageId = DateTime.now().millisecondsSinceEpoch.toString();

    debugPrint(
      "WebRTC: Sending large message ($totalLength bytes) in chunks...",
    );

    try {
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

        while ((_dataChannel?.bufferedAmount ?? 0) > 1 * 1024 * 1024) {
          await Future.delayed(const Duration(milliseconds: 50));
          if (_dataChannel?.state != RTCDataChannelState.RTCDataChannelOpen) {
            debugPrint("WebRTC: Data channel closed while waiting for buffer");
            return false;
          }
        }

        if (_dataChannel?.state == RTCDataChannelState.RTCDataChannelOpen) {
          await _dataChannel!.send(RTCDataChannelMessage(jsonEncode(packet)));
        } else {
          debugPrint("WebRTC: Data channel closed during chunked transfer");
          return false;
        }
      }
      debugPrint("WebRTC: Chunked transfer complete");
      return true;
    } catch (e) {
      debugPrint("WebRTC: Error sending chunks: $e");
      return false;
    }
  }

  Map<String, dynamic> _configuration = {
    'iceServers': [], // Will be populated dynamically
    'sdpSemantics': 'unified-plan',
    'iceTransportPolicy': 'all',
    'iceCandidatePoolSize': 10, // Pre-gather more candidates
    'bundlePolicy': 'max-bundle', // More aggressive bundling
    'rtcpMuxPolicy': 'require',
  };

  Future<void> restartIce() async {
    if (_peerConnection == null) return;

    debugPrint("WebRTC: Restarting ICE...");
    final offer = await _peerConnection!.createOffer({'iceRestart': true});
    await _peerConnection!.setLocalDescription(offer);
    await _signaling.sendSignal({'type': 'offer', 'sdp': offer.sdp});
  }

  Future<void> initialize({List<dynamic>? iceServers}) async {
    if (iceServers != null && iceServers.isNotEmpty) {
      debugPrint("WebRTC: Using dynamic ICE servers from QR/Frontend");
      _configuration['iceServers'] = iceServers;
    } else {
      debugPrint("WebRTC: No dynamic ICE servers provided, using defaults");
      _configuration['iceServers'] = [
        {
          'urls': [
            'stun:stun1.l.google.com:19302',
            'stun:stun2.l.google.com:19302',
          ],
        },
      ];
    }

    _peerConnection = await createPeerConnection(_configuration, {
      'mandatory': {},
      'optional': [
        {'DtlsSrtpKeyAgreement': true},
      ],
    });

    _peerConnection!.onConnectionState = (RTCPeerConnectionState state) {
      if (_isDisposed) return;
      debugPrint('WebRTC Connection State: $state');
      _lastState = state;
      if (!_connectionStateController.isClosed) {
        _connectionStateController.add(state);
      }

      if (state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        _signaling.stopPolling();
      }
    };

    _peerConnection!.onIceCandidate = (RTCIceCandidate candidate) {
      if (candidate.candidate == null) return;

      // Filter out candidates that are definitely not useful for remote connection
      final String candStr = candidate.candidate!;

      // Ignore localhost and redundant types if possible
      if (candStr.contains("127.0.0.1") ||
          candStr.contains("0.0.0.0") ||
          candStr.contains("::1")) {
        return;
      }

      // If we're already connected, we might not need to send more candidates
      if (_lastState ==
          RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        return;
      }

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
      try {
        final type = message['type'];
        debugPrint("WebRTC Signaling: Received message type '$type'");

        if (type == 'offer') {
          debugPrint(
            "WebRTC: Detailed Offer SDP: ${message['sdp']?.substring(0, 100)}...",
          );
          try {
            await _peerConnection!.setRemoteDescription(
              RTCSessionDescription(message['sdp'], message['type']),
            );
            debugPrint("WebRTC: Remote Description (OFFER) set SUCCESSFULLY");
            _remoteDescriptionSet = true;

            // Process any queued candidates
            final candidatesToCheck = List<RTCIceCandidate>.from(
              _candidateQueue,
            );
            _candidateQueue.clear();
            debugPrint(
              "WebRTC: Processing ${candidatesToCheck.length} queued candidates...",
            );
            for (var candidate in candidatesToCheck) {
              await _peerConnection!.addCandidate(candidate);
              debugPrint(
                "WebRTC: Added queued candidate: ${candidate.candidate?.substring(0, 30)}...",
              );
            }

            final answer = await _peerConnection!.createAnswer();
            await _peerConnection!.setLocalDescription(answer);
            debugPrint(
              "WebRTC: Local Description (ANSWER) set, sending to web...",
            );
            await _signaling.sendSignal({'type': 'answer', 'sdp': answer.sdp});
          } catch (e) {
            debugPrint("WebRTC ERROR setting remote offer: $e");
          }
        } else if (type == 'answer') {
          debugPrint("WebRTC: Received Answer SDP");
          try {
            await _peerConnection!.setRemoteDescription(
              RTCSessionDescription(message['sdp'], message['type']),
            );
            _remoteDescriptionSet = true;
            debugPrint("WebRTC: Remote Description (ANSWER) set SUCCESSFULLY");

            final candidatesToCheck = List<RTCIceCandidate>.from(
              _candidateQueue,
            );
            _candidateQueue.clear();
            for (var candidate in candidatesToCheck) {
              await _peerConnection!.addCandidate(candidate);
            }
          } catch (e) {
            debugPrint("WebRTC ERROR setting remote answer: $e");
          }
        } else if (type == 'candidate') {
          final candData = message['candidate'];
          if (candData != null) {
            final candidate = RTCIceCandidate(
              candData['candidate'],
              candData['sdpMid'],
              candData['sdpMLineIndex'],
            );

            if (_remoteDescriptionSet) {
              if (candidate.candidate?.contains("127.0.0.1") == true ||
                  candidate.candidate?.contains("0.0.0.0") == true) {
                debugPrint(
                  "WebRTC: Ignoring remote local candidate: ${candidate.candidate}",
                );
              } else {
                debugPrint("WebRTC: Adding remote candidate immediately");
                await _peerConnection!.addCandidate(candidate);
              }
            } else {
              debugPrint(
                "WebRTC: Queueing remote candidate (Offer not yet processed)",
              );
              _candidateQueue.add(candidate);
            }
          }
        } else {
          debugPrint("WebRTC Signaling: Unhandled message type: $type");
        }
      } catch (e, stack) {
        debugPrint("WebRTC Signaling Listener Error: $e");
        debugPrint(stack.toString());
      }
    });

    _signaling.startPolling();
  }

  Future<void> dispose() async {
    _isDisposed = true;
    _signaling.dispose();

    try {
      await _dataChannel?.close();
    } catch (e) {
      debugPrint("Error closing data channel: $e");
    }
    _dataChannel = null;

    try {
      await _peerConnection?.close();
      await _peerConnection?.dispose();
    } catch (e) {
      debugPrint("Error closing peer connection: $e");
    }
    _peerConnection = null;

    if (!_connectionStateController.isClosed) {
      _connectionStateController.close();
    }
    if (!_dataStreamController.isClosed) {
      _dataStreamController.close();
    }
  }
}
