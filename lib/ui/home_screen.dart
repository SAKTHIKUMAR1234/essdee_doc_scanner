import 'dart:async';
import 'dart:convert';
import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/scanner_handler.dart';
import '../services/config_service.dart';
import '../services/http_service.dart';
import '../providers/connection_provider.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  StreamSubscription? _eventSubscription;
  late ScannerHandler _scannerHandler;
  final TextEditingController _pinController = TextEditingController();
  bool _isConnecting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final isConfigured = await ConfigService().isConfigured();
      if (!isConfigured && mounted) {
        context.go('/configure');
        return;
      }

      if (mounted) {
        final provider = Provider.of<ConnectionProvider>(
          context,
          listen: false,
        );
        _scannerHandler = ScannerHandler(provider);
        _listenForEvents();
      }
    });
  }

  void _listenForEvents() {
    final provider = Provider.of<ConnectionProvider>(context, listen: false);
    _eventSubscription = provider.events.listen((event) {
      dynamic data = jsonDecode(event);
      if (data['type'] == 'camera') {
        var message = data['message'];
        switch (message) {
          case 'open_camera':
            _navigateToDocScanner();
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
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _connectWithPin() async {
    final pin = _pinController.text.trim();
    if (pin.length != 4) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please enter a 4-digit PIN'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    setState(() => _isConnecting = true);

    try {
      final baseUrl = await ConfigService().getBaseUrl();
      if (baseUrl == null) {
        throw Exception('Configuration missing');
      }

      // 1. Resolve PIN to Room ID
      final resolveResponse = await HttpService().get(
        "$baseUrl/api/method/frappe_tools.api.doc_scanner.resolve_pin",
        {"pin": pin},
      );

      String? roomId;
      if (resolveResponse != null && resolveResponse['message'] != null) {
        roomId = resolveResponse['message'].toString();
      }

      if (roomId == null || roomId.isEmpty) {
        throw Exception('Invalid or Expired PIN');
      }

      // 2. Fetch ICE servers
      final iceResponse = await HttpService().get(
        "$baseUrl/api/method/frappe_tools.api.doc_scanner.get_ice_servers",
        {},
      );

      List<dynamic>? iceServers;
      if (iceResponse != null && iceResponse['message'] != null) {
        iceServers = iceResponse['message'];
      }

      // 3. Connect using the resolved Room ID
      if (mounted) {
        final provider = Provider.of<ConnectionProvider>(
          context,
          listen: false,
        );
        provider.connect(baseUrl, roomId, iceServers: iceServers);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Connection Failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isConnecting = false);
      }
    }
  }

  void _navigateToDocScanner() {
    _scannerHandler.performScanCycle();
  }

  /*
  void _navigateToHistory() {
    context.push('/history');
  }
  */

  @override
  Widget build(BuildContext context) {
    final connectionProvider = Provider.of<ConnectionProvider>(context);

    // Subtle, clean professional background
    final decoration = BoxDecoration(
      color: Theme.of(context).scaffoldBackgroundColor,
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Theme.of(context).scaffoldBackgroundColor,
          Theme.of(context).primaryColor.withValues(alpha: 0.02),
        ],
      ),
    );

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Image.asset(
          'assets/images/app_icon.png',
          height: 36,
          filterQuality: FilterQuality.high,
          // Since it's a black logo and we are on a light background, no need to tint.
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: IconButton(
              icon: const Icon(Icons.settings_rounded),
              tooltip: 'Settings',
              onPressed: () => context.push('/configure'),
            ),
          ),
          /*
          Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: IconButton(
              icon: const Icon(Icons.history_rounded),
              tooltip: 'Scan History',
              onPressed: _navigateToHistory,
            ),
          ),
          */
          if (connectionProvider.status == ConnectionStatus.connected)
            Padding(
              padding: const EdgeInsets.only(right: 12.0),
              child: IconButton.filled(
                style: IconButton.styleFrom(
                  backgroundColor: Theme.of(
                    context,
                  ).colorScheme.error.withValues(alpha: 0.1),
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                icon: const Icon(Icons.link_off_rounded),
                onPressed: () => connectionProvider.disconnect(),
              ),
            ),
        ],
      ),
      body: Container(
        decoration: decoration,
        width: double.infinity,
        height: double.infinity,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: _buildBody(connectionProvider),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(ConnectionProvider provider) {
    switch (provider.status) {
      case ConnectionStatus.disconnected:
        return LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    children: [
                      const Spacer(),
                      Hero(
                        tag: 'logo_hero',
                        child: Container(
                          padding: const EdgeInsets.all(40),
                          decoration: BoxDecoration(
                            color: Theme.of(
                              context,
                            ).primaryColor.withValues(alpha: 0.05),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.document_scanner_rounded,
                            size: 100,
                            color: Theme.of(context).primaryColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: 48),
                      Text(
                        "Essdee Scanner",
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              fontWeight: FontWeight.w900,
                              letterSpacing: -1,
                              color: Theme.of(context).primaryColor,
                            ),
                      ),
                      const SizedBox(height: 12),
                      const SizedBox(height: 12),
                      Text(
                        "Enter the 4-digit PIN displayed on the web portal.",
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: Theme.of(
                            context,
                          ).colorScheme.onSurface.withValues(alpha: 0.5),
                          height: 1.4,
                        ),
                      ),
                      const Spacer(),
                      TextField(
                        controller: _pinController,
                        keyboardType: TextInputType.number,
                        maxLength: 4,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              fontWeight: FontWeight.bold,
                              letterSpacing: 8,
                            ),
                        decoration: InputDecoration(
                          hintText: "0000",
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide.none,
                          ),
                          filled: true,
                          fillColor: Theme.of(context).cardColor,
                          counterText: "",
                        ),
                        onSubmitted: (_) => _connectWithPin(),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        height: 64,
                        child: ElevatedButton.icon(
                          onPressed: _isConnecting ? null : _connectWithPin,
                          icon: _isConnecting
                              ? const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.login_rounded),
                          label: Text(
                            _isConnecting ? "Connecting..." : "Connect",
                          ),
                        ),
                      ),
                      const SizedBox(height: 48),
                    ],
                  ),
                ),
              ),
            );
          },
        );

      case ConnectionStatus.connecting:
        return Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 48,
                height: 48,
                child: CircularProgressIndicator(
                  color: Theme.of(context).primaryColor,
                  strokeWidth: 4,
                ),
              ),
              const SizedBox(height: 32),
              Text(
                "Connecting...",
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        );

      case ConnectionStatus.connected:
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Spacer(),
            Container(
              padding: const EdgeInsets.all(40),
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.05),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.task_alt_rounded,
                size: 100,
                color: Colors.green,
              ),
            ),
            const SizedBox(height: 32),
            Text(
              "Session Active",
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w900,
                letterSpacing: -1,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: Theme.of(context).primaryColor.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(100),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Colors.green,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      "Connected (Room: ${provider.roomId})",
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(
                          context,
                        ).primaryColor.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              height: 64,
              child: ElevatedButton.icon(
                onPressed: _navigateToDocScanner,
                icon: const Icon(Icons.document_scanner_rounded),
                label: const Text("Launch Quick Scan"),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: OutlinedButton.icon(
                onPressed: () => provider.disconnect(),
                icon: const Icon(Icons.logout_rounded, size: 20),
                label: const Text("End Session"),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                  side: BorderSide(
                    color: Theme.of(
                      context,
                    ).colorScheme.error.withValues(alpha: 0.2),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 48),
          ],
        );
    }
  }
}
