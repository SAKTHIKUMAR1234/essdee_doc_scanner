import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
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
        pageLimit: 1,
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
          _statusMessage = "Saving document...";
        });

        for (int i = 0; i < pictures.length; i++) {
          if (!mounted) break;

          setState(() {
            _statusMessage = "Saving page ${i + 1} of ${pictures.length}...";
          });

          final path = pictures[i];
          final bytes = await File(path).readAsBytes();
          await _processAndSave(bytes);
        }

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Document(s) saved and queuing for upload!'),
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
      debugPrint("Scan Error (Caught in UI): $e");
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

  Future<void> _processAndSave(Uint8List imageBytes) async {
    debugPrint(
      "DocScanner: _processAndSave called with ${imageBytes.length} bytes",
    );
    try {
      final compressedBytes = await FlutterImageCompress.compressWithList(
        imageBytes,
        minWidth: 1600,
        minHeight: 1200,
        quality: 80,
        format: CompressFormat.jpeg,
      );

      debugPrint(
        "DocScanner: Optimized size: ${compressedBytes.length} bytes (Reduction: ${((1 - (compressedBytes.length / imageBytes.length)) * 100).toStringAsFixed(1)}%)",
      );

      // Direct WebRTC Transmission
      final base64Image = base64Encode(compressedBytes);
      debugPrint(
        "DocScanner: Base64 payload size: ${base64Image.length} chars",
      );

      if (mounted) {
        final provider = Provider.of<ConnectionProvider>(
          context,
          listen: false,
        );
        await provider.sendData(
          jsonEncode({
            'type': 'document',
            'format': 'image/jpeg',
            'data': base64Image,
          }),
        );
      }

      /*
      // Save to permanent storage
      final directory = await getApplicationDocumentsDirectory();
      final fileName = 'scan_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final savedPath = p.join(directory.path, fileName);
      final file = File(savedPath);
      await file.writeAsBytes(compressedBytes);

      debugPrint("DocScanner: Saved to file $savedPath");

      // Add to sync queue
      debugPrint("DocScanner: Calling SyncService.addToQueue...");
      await SyncService().addToQueue(savedPath);
      debugPrint("DocScanner: SyncService.addToQueue returned.");
      */
    } catch (e) {
      debugPrint("DocScanner CRITICAL ERROR: _processAndSave failed: $e");
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // backgroundColor: Colors.black, // Removed to use default theme (Light)
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: Theme.of(context).primaryColor),
            const SizedBox(height: 24),
            Text(
              _isProcessing ? _statusMessage : "Launching Scanner...",
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(fontSize: 16),
            ),
          ],
        ),
      ),
    );
  }
}
