import 'dart:io';
import 'package:flutter/material.dart';
import '../services/database_helper.dart';
import '../services/sync_service.dart';

class ScanHistoryScreen extends StatefulWidget {
  const ScanHistoryScreen({super.key});

  @override
  State<ScanHistoryScreen> createState() => _ScanHistoryScreenState();
}

class _ScanHistoryScreenState extends State<ScanHistoryScreen> {
  List<Map<String, dynamic>> _images = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadHistory();
    // Listen for sync updates to refresh list
    SyncService().onSyncStateChanged.listen((_) {
      if (mounted) _loadHistory();
    });
  }

  Future<void> _loadHistory() async {
    final images = await DatabaseHelper().getAllImages();
    debugPrint('ScanHistoryScreen: Loaded ${images.length} images from DB');
    if (mounted) {
      setState(() {
        _images = images;
        _isLoading = false;
      });
    }
  }

  Future<void> _clearHistory() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear History?'),
        content: const Text(
          'This will delete all history records. Files might remain if not managed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await DatabaseHelper().deleteAllImages();
      // Optionally clean up files from disk here if needed, but for now we just clear DB history
      // as requested "when i clear the cache... i need a way to see how much images i have scanned"
      // Detailed file cleanup might be a separate maintenance task.
      await _loadHistory();
    }
  }

  Future<void> _manualSync() async {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Starting manual sync...')));
    await SyncService().retrySync();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan History'),
        actions: [
          IconButton(
            icon: const Icon(Icons.sync),
            onPressed: _manualSync,
            tooltip: 'Retry Sync',
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: _clearHistory,
            tooltip: 'Clear History',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _images.isEmpty
          ? Center(
              child: Text(
                'No scan history found.',
                style: theme.textTheme.bodyMedium?.copyWith(color: Colors.grey),
              ),
            )
          : ListView.separated(
              itemCount: _images.length,
              padding: const EdgeInsets.all(16),
              separatorBuilder: (ctx, i) => const Divider(),
              itemBuilder: (context, index) {
                final item = _images[index];
                final status = item['status'] as String;
                final thumbPath = item['thumbnail_path'] as String?;
                final date = DateTime.fromMillisecondsSinceEpoch(
                  item['created_at'],
                );

                final bool isPending = status == 'pending';

                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: theme.cardColor,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: Colors.grey.withValues(alpha: 0.2),
                      ),
                      image: thumbPath != null && File(thumbPath).existsSync()
                          ? DecorationImage(
                              image: FileImage(File(thumbPath)),
                              fit: BoxFit.cover,
                            )
                          : null,
                    ),
                    child: thumbPath == null || !File(thumbPath).existsSync()
                        ? Icon(Icons.image, color: theme.disabledColor)
                        : null,
                  ),
                  title: Text(
                    isPending ? 'Pending Upload (Saved)' : 'Sent Successfully',
                    style: TextStyle(
                      color: isPending ? Colors.orange : Colors.green,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(
                    '${date.toLocal()}',
                    style: theme.textTheme.bodyMedium,
                  ),
                  trailing: isPending
                      ? const Icon(
                          Icons.cloud_upload_outlined,
                          color: Colors.orange,
                        )
                      : const Icon(
                          Icons.check_circle_outline,
                          color: Colors.green,
                        ),
                );
              },
            ),
    );
  }
}
