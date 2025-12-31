import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../providers/connection_provider.dart';

class DocScannerScreen extends StatefulWidget {
  const DocScannerScreen({super.key});

  @override
  State<DocScannerScreen> createState() => _DocScannerScreenState();
}

class _DocScannerScreenState extends State<DocScannerScreen> {
  bool _isProcessing = false;
  String _statusMessage = "";
  late DocumentScanner _documentScanner;

  @override
  void initState() {
    super.initState();
    _documentScanner = DocumentScanner(
      options: DocumentScannerOptions(
        documentFormat: DocumentFormat.jpeg,
        mode: ScannerMode.full,
        isGalleryImport: true,
        pageLimit: 1000,
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startScan();
    });
  }

  @override
  void dispose() {
    _documentScanner.close();
    super.dispose();
  }

  Future<void> _startScan() async {
    if (_isProcessing) return;

    try {
      final result = await _documentScanner.scanDocument();
      final pictures = result.images;

      if (pictures.isNotEmpty) {
        if (!mounted) return;
        setState(() {
          _isProcessing = true;
          _statusMessage = "Preparing document...";
        });

        for (int i = 0; i < pictures.length; i++) {
          if (!mounted) break;

          setState(() {
            _statusMessage = "Sending page ${i + 1} of ${pictures.length}...";
          });

          final path = pictures[i];
          final bytes = await File(path).readAsBytes();
          await _processAndSend(bytes);
        }

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Document(s) sent successfully!'),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 1),
            ),
          );
          context.pop();
        }
      } else {
        // If user cancelled, go back
        if (mounted) context.pop();
      }
    } catch (e) {
      debugPrint("Scan Error: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
        context.pop();
      }
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _statusMessage = "";
        });
      }
    }
  }

  Future<void> _processAndSend(Uint8List imageBytes) async {
    try {
      final compressedBytes = await FlutterImageCompress.compressWithList(
        imageBytes,
        minWidth: 1920,
        minHeight: 1080,
        quality: 90,
        format: CompressFormat.webp,
      );

      debugPrint("DocScanner: Processed size: ${compressedBytes.length} bytes");
      final base64Image = base64Encode(compressedBytes);

      final provider = Provider.of<ConnectionProvider>(context, listen: false);
      final success = await provider.sendData(
        jsonEncode({
          'type': 'document',
          'format': 'image/jpeg',
          'data': base64Image,
        }),
      );

      if (!success) {
        throw Exception("Failed to send data (Connection lost?)");
      }
    } catch (e) {
      debugPrint("Processing or Sending Error: $e");
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(color: Colors.white),
            const SizedBox(height: 24),
            Text(
              _isProcessing ? _statusMessage : "Launching Scanner...",
              style: const TextStyle(color: Colors.white, fontSize: 16),
            ),
          ],
        ),
      ),
    );
  }
}
