import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:provider/provider.dart';
import 'package:essdee_scanner/providers/connection_provider.dart';
import 'package:essdee_scanner/ui/theme.dart';
import 'package:essdee_scanner/config/app_router.dart';
import 'package:essdee_scanner/config/globals.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  static const channel = MethodChannel('opencv_scanner');

  Future<void> testOpenCV() async {
    final res = await channel.invokeMethod('ping');
    print(res); // must print "pong"
  }

  @override
  Widget build(BuildContext context) {
    testOpenCV();
    return MultiProvider(
      providers: [ChangeNotifierProvider(create: (_) => ConnectionProvider())],
      child: MaterialApp.router(
        scaffoldMessengerKey: scaffoldMessengerKey,
        title: 'Essdee Scanner',
        theme: AppTheme.lightTheme,
        routerConfig: appRouter,
        debugShowCheckedModeBanner: false,
      ),
    );
  }
}
