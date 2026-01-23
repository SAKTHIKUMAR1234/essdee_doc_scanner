import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_code_scanner_plus/qr_code_scanner_plus.dart';
import '../services/config_service.dart';

class ConfigurationScreen extends StatefulWidget {
  const ConfigurationScreen({super.key});

  @override
  State<ConfigurationScreen> createState() => _ConfigurationScreenState();
}

class _ConfigurationScreenState extends State<ConfigurationScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _urlController = TextEditingController();
  final GlobalKey qrKey = GlobalKey(debugLabel: 'QR');
  QRViewController? controller;
  bool _isProcessing = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadSavedConfig();
  }

  Future<void> _loadSavedConfig() async {
    final url = await ConfigService().getBaseUrl();
    if (url != null && mounted) {
      setState(() {
        _urlController.text = url;
      });
    }
  }

  @override
  void reassemble() {
    super.reassemble();
    if (Platform.isAndroid) {
      controller?.pauseCamera();
    } else if (Platform.isIOS) {
      controller?.resumeCamera();
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _urlController.dispose();
    controller?.dispose();
    super.dispose();
  }

  Future<void> _saveConfig(String url) async {
    setState(() {
      _errorMessage = null;
      _isProcessing = true;
    });

    try {
      // Basic validation
      if (!url.startsWith('http')) {
        throw Exception('URL must start with http:// or https://');
      }

      await ConfigService().saveBaseUrl(url);

      if (mounted) {
        context.go('/'); // Navigate to home after successful config
      }
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _isProcessing = false;
      });
      // Resume camera if we were scanning
      if (_tabController.index == 0) {
        controller?.resumeCamera();
      }
    }
  }

  void _onQRViewCreated(QRViewController controller) {
    this.controller = controller;
    controller.scannedDataStream.listen((scanData) async {
      if (_isProcessing) return;
      if (scanData.code == null) return;

      controller.pauseCamera(); // Pause while processing

      try {
        final data = jsonDecode(scanData.code!);
        final String? url =
            data['u'] ?? data['server_url']; // Added server_url support

        if (url != null) {
          await _saveConfig(url);
        } else {
          _showError("Invalid QR: Missing server URL");
          controller.resumeCamera();
        }
      } catch (e) {
        // Maybe just a raw URL?
        if (scanData.code!.startsWith('http')) {
          await _saveConfig(scanData.code!);
        } else {
          _showError("Invalid QR Format");
          controller.resumeCamera();
        }
      }
    });
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Setup Application"),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.qr_code), text: "Scan QR"),
            Tab(icon: Icon(Icons.edit), text: "Manual Entry"),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          // QR Scan Tab
          Column(
            children: [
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
                  child: Text(
                    "Scan the configuration QR code from the web portal",
                    style: Theme.of(context).textTheme.bodyLarge,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ],
          ),
          // Manual Entry Tab
          Center(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      "Enter Server URL",
                      style: Theme.of(context).textTheme.headlineSmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    TextField(
                      controller: _urlController,
                      decoration: const InputDecoration(
                        labelText: "Server URL",
                        hintText: "https://example.com",
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.link),
                      ),
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                    ),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        _errorMessage!,
                        style: const TextStyle(color: Colors.red),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: 32),
                    ElevatedButton(
                      onPressed: _isProcessing
                          ? null
                          : () => _saveConfig(_urlController.text),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: _isProcessing
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text("Save Configuration"),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
