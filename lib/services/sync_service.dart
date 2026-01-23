import 'dart:async';

class SyncService {
  static final SyncService _instance = SyncService._internal();

  // Broadcast stream for UI updates
  final StreamController<void> _updateController =
      StreamController<void>.broadcast();

  factory SyncService() => _instance;

  SyncService._internal();

  Stream<void> get onSyncStateChanged => _updateController.stream;

  /*
  void setSendCallback(Future<bool> Function(String data) callback) {
    _sendDataCallback = callback;
  }
  */

  Future<void> addToQueue(String imagePath) async {
    /*
    debugPrint("SyncService: addToQueue called for $imagePath");
    // Generate thumbnail
    String? thumbnailPath;
    try {
      final file = File(imagePath);
      final directory = await getApplicationDocumentsDirectory();
      final thumbName = 'thumb_${p.basename(imagePath)}.jpg';
      final targetPath = p.join(directory.path, thumbName);

      final result = await FlutterImageCompress.compressAndGetFile(
        file.absolute.path,
        targetPath,
        minWidth: 200,
        minHeight: 200,
        quality: 50,
        format: CompressFormat.jpeg,
      );

      if (result != null) {
        thumbnailPath = result.path;
      }
    } catch (e) {
      debugPrint("SyncService: Error generating thumbnail: $e");
    }

    await DatabaseHelper().insertImage(imagePath, thumbnailPath: thumbnailPath);
    _notifyListeners();
    // Try to process immediately if possible
    */
  }

  Future<void> retrySync() async {
    processQueue();
  }

  Future<void> processQueue() async {
    /*
    if (_isSyncing || _sendDataCallback == null) return;

    _isSyncing = true;
    _notifyListeners(); // Notify sync start

    try {
      final pendingImages = await DatabaseHelper().getPendingImages();

      if (pendingImages.isEmpty) {
        _isSyncing = false;
        _notifyListeners();
        return;
      }

      debugPrint("SyncService: Found ${pendingImages.length} pending images.");

      for (var image in pendingImages) {
        try {
          final int id = image['id'];
          final String path = image['image_path'];
          final File file = File(path);

          if (!await file.exists()) {
            debugPrint(
              "SyncService: File not found at $path. Deleting record.",
            );
            // await DatabaseHelper().deleteImage(id); // Keep commented out during debugging to see history entries even if file lost
            _notifyListeners();
            continue;
          }

          final bytes = await file.readAsBytes();
          final base64Image = base64Encode(bytes);

          final success = await _sendDataCallback!(
            jsonEncode({
              'type': 'document',
              'format': 'image/jpeg',
              'data': base64Image,
            }),
          );

          if (success) {
            await DatabaseHelper().updateImageStatus(id, 'sent');
            debugPrint("SyncService: Image $id sent successfully.");
            _notifyListeners(); // Update UI for each success
          } else {
            debugPrint(
              "SyncService: Failed to send image $id. Keeping in queue.",
            );
            // If one fails, likely connection is bad, stop processing loop
            break;
          }
        } catch (e) {
          debugPrint("SyncService: Error processing image ${image['id']}: $e");
        }
      }
    } catch (e) {
      debugPrint("SyncService: Error in processQueue: $e");
    } finally {
      _isSyncing = false;
      _notifyListeners(); // Notify sync end
    }
    */
  }

  /*
  void _notifyListeners() {
    Future.microtask(() {
      if (!_updateController.isClosed) {
        _updateController.add(null);
      }
    });
  }
  */
}
