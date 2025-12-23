import 'dart:async';
import 'dart:convert';
import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/connection_provider.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  StreamSubscription? _eventSubscription;
  bool _isCameraOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _listenForEvents();
    });
  }

  void _listenForEvents() {
    final provider = Provider.of<ConnectionProvider>(context, listen: false);
    _eventSubscription = provider.events.listen((event) {
      dynamic data = jsonDecode(event);
      if (data['type'] == 'camera') {
        var message = data['message'];
        switch (message) {
          case 'camera_opened':
            if (!_isCameraOpen) {
              _navigateToDocScanner();
            }
            break;
          case 'camera_closed':
            if (_isCameraOpen) {
              _navigateToHome();
            }
            break;
          default:
            debugPrint('Received unknown camera message: $message');
        }
      }
    });
  }

  @override
  void dispose() {
    _eventSubscription?.cancel();
    super.dispose();
  }

  void _navigateToHome() {
    if (_isCameraOpen) {
      setState(() => _isCameraOpen = false);
    }
    context.go('/');
  }

  void _navigateToQRScanner() {
    context.push('/scan');
  }

  void _navigateToDocScanner() {
    if (!_isCameraOpen) {
      setState(() => _isCameraOpen = true);
      context.push('/camera').then((_) {
        if (mounted) {
          setState(() => _isCameraOpen = false);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final connectionProvider = Provider.of<ConnectionProvider>(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text("Essdee Scanner"),
        actions: [
          if (connectionProvider.status == ConnectionStatus.connected)
            IconButton(
              icon: const Icon(Icons.link_off),
              onPressed: () {
                connectionProvider.disconnect();
              },
            ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: _buildBody(connectionProvider),
        ),
      ),
    );
  }

  Widget _buildBody(ConnectionProvider provider) {
    switch (provider.status) {
      case ConnectionStatus.disconnected:
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.qr_code_scanner,
              size: 100,
              color: Theme.of(context).primaryColor,
            ),
            const SizedBox(height: 32),
            Text(
              "Not Connected",
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 16),
            const Text(
              "Scan the QR code on the web app to connect.",
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 48),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _navigateToQRScanner,
                icon: const Icon(Icons.qr_code),
                label: const Text("Scan QR Code"),
              ),
            ),
          ],
        );

      case ConnectionStatus.connecting:
        return const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text("Connecting to server..."),
          ],
        );

      case ConnectionStatus.connected:
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_circle,
                size: 80,
                color: Colors.green,
              ),
            ),
            const SizedBox(height: 32),
            Text(
              "Connected",
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 8),
            Text(
              "Room: ${provider.roomId}",
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(color: Colors.grey),
            ),
            const SizedBox(height: 48),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _navigateToDocScanner,
                icon: const Icon(Icons.document_scanner),
                label: const Text("Scan Document"),
              ),
            ),
          ],
        );
    }
  }
}
