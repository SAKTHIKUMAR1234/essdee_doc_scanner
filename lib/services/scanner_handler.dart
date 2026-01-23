import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import '../providers/connection_provider.dart';

class ScannerHandler {
  final AudioPlayer _audioPlayer = AudioPlayer();
  final ConnectionProvider _connectionProvider;
  bool _isScanning = false;

  ScannerHandler(this._connectionProvider) {
    _audioPlayer.setSource(AssetSource('sounds/beep.mp3'));
  }

  Future<void> performScanCycle() async {
    if (_isScanning) return;
    _isScanning = true;

    final options = DocumentScannerOptions(
      mode: ScannerMode.full,
      isGalleryImport: false,
      pageLimit: 1,
      documentFormat: DocumentFormat.jpeg,
    );
    final scanner = DocumentScanner(options: options);

    try {
      final result = await scanner.scanDocument();
      if (result.images.isNotEmpty) {
        await _audioPlayer.resume();
        final path = result.images.first;
        final bytes = await File(path).readAsBytes();
        await _processAndSend(bytes);
      }
    } catch (e) {
      print("Scan Error: $e");
    } finally {
      _isScanning = false;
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

      print("DocScanner: Processed size: ${compressedBytes.length} bytes");
      final base64Image = base64Encode(compressedBytes);

      final success = await _connectionProvider.sendData(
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
      print("Processing or Sending Error: $e");
      rethrow;
    }
  }
}
