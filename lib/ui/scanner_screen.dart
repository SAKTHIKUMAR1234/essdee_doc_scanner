import 'dart:ui';
import 'dart:io';
import 'package:go_router/go_router.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:qr_code_scanner_plus/qr_code_scanner_plus.dart';
import 'package:provider/provider.dart';
import '../services/http_service.dart';
import '../providers/connection_provider.dart';

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  final GlobalKey qrKey = GlobalKey(debugLabel: 'QR');
  QRViewController? controller;
  bool _isProcessing = false;

  @override
  void reassemble() {
    super.reassemble();
    if (Platform.isAndroid) {
      controller!.pauseCamera();
    } else if (Platform.isIOS) {
      controller!.resumeCamera();
    }
  }

  void _onQRViewCreated(QRViewController controller) {
    this.controller = controller;
    controller.scannedDataStream.listen((scanData) async {
      if (_isProcessing) return;
      await _handleCode(scanData.code);
    });
  }

  Future<void> _handleCode(String? rawValue) async {
    // Added async keyword
    if (rawValue == null || _isProcessing) return;

    try {
      final Map<String, dynamic> data = jsonDecode(rawValue);

      final String? roomId = data['r'] ?? data['room'];
      final String? url = data['u'] ?? data['server_url'];
      final String? deviceType = data['dt'] ?? data['device_type'];

      if (deviceType != 'web') {
        _showError('Invalid QR format: not a web client');
        return;
      }

      if (url != null && roomId != null) {
        setState(() {
          _isProcessing = true;
        });

        controller?.pauseCamera();

        try {
          final iceResponse = await HttpService().get(
            "$url/api/method/frappe_tools.api.doc_scanner.get_ice_servers",
            {},
          );

          List<dynamic>? iceServers;
          if (iceResponse != null && iceResponse['message'] != null) {
            iceServers = iceResponse['message'];
          }

          final connectionProvider = Provider.of<ConnectionProvider>(
            context,
            listen: false,
          );
          connectionProvider.connect(url, roomId, iceServers: iceServers);

          if (mounted) {
            context.pop();
          }
        } catch (e) {
          debugPrint("Failed to fetch ICE servers: $e");
          _showError('Connection failed: Could not fetch setup details');
          setState(() {
            _isProcessing = false;
          });
          controller?.resumeCamera();
        }
        return;
      } else {
        _showError('Invalid QR format: missing url or roomId');
      }
    } catch (e) {
      debugPrint("Scan Error: $e");
      // JSON decode error usually means it's not our QR code
      // Just ignore it or show succinct error
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  @override
  void dispose() {
    controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('Connect Portal'),
        backgroundColor: Colors.transparent,
      ),
      body: Stack(
        children: <Widget>[
          QRView(
            key: qrKey,
            onQRViewCreated: _onQRViewCreated,
            overlay: QrScannerOverlayShape(
              borderColor: Theme.of(context).primaryColor,
              borderRadius: 24,
              borderLength: 40,
              borderWidth: 12,
              cutOutSize: 280,
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                const Spacer(),
                Container(
                  margin: const EdgeInsets.all(24),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 20,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.surface.withValues(alpha: 0.8),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.1),
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 20,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.info_outline_rounded,
                                  color: Theme.of(context).primaryColor,
                                ),
                                const SizedBox(width: 12),
                                const Expanded(
                                  child: Text(
                                    "Point your camera at the QR code displayed on the web application.",
                                    style: TextStyle(
                                      fontWeight: FontWeight.w500,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (_isProcessing) ...[
                              const SizedBox(height: 20),
                              const LinearProgressIndicator(),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
