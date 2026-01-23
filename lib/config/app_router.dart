import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';
import '../ui/home_screen.dart';
import '../ui/scanner_screen.dart';
import '../ui/doc_scanner_screen.dart';
import '../ui/scan_history_screen.dart';
import '../ui/configuration_screen.dart';

final GoRouter appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      builder: (BuildContext context, GoRouterState state) {
        return const HomeScreen();
      },
      routes: [
        GoRoute(
          path: 'scan',
          builder: (BuildContext context, GoRouterState state) {
            return const ScannerScreen();
          },
        ),
        GoRoute(
          path: 'camera',
          builder: (BuildContext context, GoRouterState state) {
            return const DocScannerScreen();
          },
        ),
        GoRoute(
          path: 'history',
          builder: (BuildContext context, GoRouterState state) {
            return const ScanHistoryScreen();
          },
        ),
      ],
    ),
    GoRoute(
      path: '/configure',
      builder: (BuildContext context, GoRouterState state) {
        return const ConfigurationScreen();
      },
    ),
  ],
);
