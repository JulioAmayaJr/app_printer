import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import 'providers/app_provider.dart';
import 'screens/home_screen.dart';
import 'services/background_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Android 13+ requires POST_NOTIFICATIONS at runtime; startForeground() crashes without it.
  await Permission.notification.request();
  await AppBackgroundService.init();
  runApp(const ThermalPrintApp());
}

class ThermalPrintApp extends StatefulWidget {
  const ThermalPrintApp({super.key});

  @override
  State<ThermalPrintApp> createState() => _ThermalPrintAppState();
}

class _ThermalPrintAppState extends State<ThermalPrintApp> {
  static const _printFileChannel =
      MethodChannel('com.codefactory.thermal_print/print_file');

  void _initPrintFileChannel() {
    // Hot start: CodePrintService calls invokeMethod("printFile") directly.
    _printFileChannel.setMethodCallHandler((call) async {
      if (call.method == 'printFile') {
        final path = call.arguments as String?;
        if (path != null && path.isNotEmpty) {
          _provider?.enqueuePrintJob(path: path, mimeType: 'application/pdf');
        }
      }
    });
    // Cold start: path was stored in pendingFilePath before Dart handler was ready.
    _printFileChannel.invokeMethod<String>('getPendingFile').then((path) {
      if (path != null && path.isNotEmpty) {
        _provider?.enqueuePrintJob(path: path, mimeType: 'application/pdf');
      }
    }).catchError((_) {});
  }

  StreamSubscription? _intentSub;
  AppProvider? _provider;

  @override
  void initState() {
    super.initState();
    _initSharingIntent();
    _initPrintFileChannel();
  }

  void _initSharingIntent() {
    // File shared to launch the app
    ReceiveSharingIntent.instance.getInitialMedia().then((files) {
      if (files.isNotEmpty) _handleShared(files);
    });

    // File shared while app is already running
    _intentSub = ReceiveSharingIntent.instance.getMediaStream().listen((files) {
      if (files.isNotEmpty) _handleShared(files);
    });
  }

  void _handleShared(List<SharedMediaFile> files) {
    for (final f in files) {
      final mime = f.mimeType ?? _guessMime(f.path);
      _provider?.enqueuePrintJob(path: f.path, mimeType: mime);
    }
    ReceiveSharingIntent.instance.reset();
  }

  String _guessMime(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.txt')) return 'text/plain';
    return 'application/octet-stream';
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (ctx) {
        final p = AppProvider();
        _provider = p;
        return p;
      },
      child: MaterialApp(
        title: 'code_print',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF1A73E8),
          ),
          useMaterial3: true,
        ),
        darkTheme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF1A73E8),
            brightness: Brightness.dark,
          ),
          useMaterial3: true,
        ),
        home: const HomeScreen(),
      ),
    );
  }

  @override
  void dispose() {
    _intentSub?.cancel();
    super.dispose();
  }
}
