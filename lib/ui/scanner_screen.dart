import 'dart:io';
import 'package:go_router/go_router.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:qr_code_scanner_plus/qr_code_scanner_plus.dart';
import 'package:provider/provider.dart';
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
    controller.scannedDataStream.listen((scanData) {
      if (_isProcessing) return;
      _handleCode(scanData.code);
    });
  }

  void _handleCode(String? rawValue) {
    if (rawValue == null || _isProcessing) return;

    try {
      final Map<String, dynamic> data = jsonDecode(rawValue);

      if (data['device_type'] != 'web') {
        _showError('Invalid QR format: not a web client');
        return;
      }

      if (data.containsKey('server_url') && data.containsKey('room')) {
        setState(() {
          _isProcessing = true;
        });

        // Stop camera before processing
        controller?.pauseCamera();

        final String url = data['server_url'];
        final String roomId = data['room'];
        final List<dynamic>? iceServers = data['ice_servers'];

        final connectionProvider = Provider.of<ConnectionProvider>(
          context,
          listen: false,
        );
        connectionProvider.connect(url, roomId, iceServers: iceServers);

        if (mounted) {
          context.pop();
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
      appBar: AppBar(title: const Text('Scan QR Code')),
      body: Column(
        children: <Widget>[
          Expanded(
            flex: 5,
            child: QRView(
              key: qrKey,
              onQRViewCreated: _onQRViewCreated,
              overlay: QrScannerOverlayShape(
                borderColor: Theme.of(context).primaryColor,
                borderRadius: 10,
                borderLength: 30,
                borderWidth: 10,
                cutOutSize: 300,
              ),
            ),
          ),
          Expanded(
            flex: 1,
            child: Center(
              child: const Text('Scan the QR code from the web app'),
            ),
          ),
        ],
      ),
    );
  }
}
