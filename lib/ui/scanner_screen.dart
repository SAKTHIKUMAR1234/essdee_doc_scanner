import 'package:go_router/go_router.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';
import '../providers/connection_provider.dart';

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  bool _isProcessing = false;

  void _handleBarcode(BarcodeCapture capture) {
    if (_isProcessing) return;
    final List<Barcode> barcodes = capture.barcodes;

    for (final barcode in barcodes) {
      if (barcode.rawValue != null) {
        try {
          final String code = barcode.rawValue!;
          final Map<String, dynamic> data = jsonDecode(code);

          if (data['device_type'] != 'web') {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Invalid QR format: not a valid JSON'),
                ),
              );
            }
            return;
          }

          print(data);

          if (data.containsKey('server_url') && data.containsKey('room')) {
            setState(() {
              _isProcessing = true;
            });

            final String url = data['server_url'];
            final String roomId = data['room'];

            final connectionProvider = Provider.of<ConnectionProvider>(
              context,
              listen: false,
            );
            connectionProvider.connect(url, roomId);

            if (mounted) {
              context.pop();
            }
            return;
          } else {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Invalid QR format: missing url or roomId'),
                ),
              );
            }
          }
        } catch (e) {
          debugPrint("Scan Error: $e");
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Invalid QR format: not a valid JSON'),
              ),
            );
          }
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan QR Code')),
      body: MobileScanner(onDetect: _handleBarcode),
    );
  }
}
