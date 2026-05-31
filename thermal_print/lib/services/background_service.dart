import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/print_settings.dart';
import '../models/printer_config.dart';
import '../services/notification_service.dart';
import '../services/printer_service.dart';
import '../utils/escpos_encoder.dart';
import '../utils/pdf_converter.dart';

// Keys for SharedPreferences (shared between UI isolate and service isolate)
const _kPrinters = 'printers';
const _kSettings = 'print_settings';

// Service event names
const _evPrint = 'print';
const _evTestPrint = 'test_print';
const _evStatusUpdate = 'status_update';
const _evJobUpdate = 'job_update';
const _evStop = 'stop_service';

/// Initialises and manages the Flutter background service.
class AppBackgroundService {
  static Future<void> init() async {
    WidgetsFlutterBinding.ensureInitialized();
    await NotificationService.init();

    final service = FlutterBackgroundService();
    await service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: _onServiceStart,
        autoStart: false,
        isForegroundMode: true,
        notificationChannelId: 'printer_service_channel',
        initialNotificationTitle: 'Thermal Print',
        initialNotificationContent: 'Starting…',
        foregroundServiceNotificationId: 888,
        foregroundServiceTypes: [AndroidForegroundType.connectedDevice],
      ),
      iosConfiguration: IosConfiguration(autoStart: false),
    );

    if (!await service.isRunning()) {
      service.startService();
    }
  }

  /// Enqueue a print job (called from UI isolate).
  static void sendPrintJob({
    required String path,
    required String mimeType,
    int? copies,
  }) {
    FlutterBackgroundService().invoke(_evPrint, {
      'path': path,
      'mimeType': mimeType,
      'copies': copies ?? 1,
    });
  }

  /// Request a test page (called from UI isolate).
  static void requestTestPrint() {
    FlutterBackgroundService().invoke(_evTestPrint, {});
  }

  /// Stream of status updates broadcast from the service isolate.
  static Stream<Map<String, dynamic>?> get statusStream =>
      FlutterBackgroundService().on(_evStatusUpdate);

  /// Stream of job updates broadcast from the service isolate.
  static Stream<Map<String, dynamic>?> get jobStream =>
      FlutterBackgroundService().on(_evJobUpdate);
}

// ---------------------------------------------------------------------------
// Background service entry point — runs in a separate Dart isolate.
// ---------------------------------------------------------------------------

@pragma('vm:entry-point')
void _onServiceStart(ServiceInstance service) async {
  WidgetsFlutterBinding.ensureInitialized();

  // Needed to use plugins inside the background isolate
  // (flutter_background_service_android registers them automatically)
  await NotificationService.init();

  final printer = PrinterService();
  final prefs = await SharedPreferences.getInstance();

  // Load default printer
  PrinterConfig? config = _loadDefaultPrinter(prefs);
  PrintSettings settings = _loadSettings(prefs);

  void broadcastStatus(String status, String name) {
    service.invoke(_evStatusUpdate, {'status': status, 'name': name});
    NotificationService.updatePrinterStatus(
      _statusFromString(status),
      name,
    );
    if (service is AndroidServiceInstance) {
      service.setForegroundNotificationInfo(
        title: 'Thermal Print',
        content: '$status • $name',
      );
    }
  }

  // Watch printer connection status
  printer.statusStream.listen((s) {
    broadcastStatus(s.name, config?.name ?? 'No printer');
  });

  // Connect to default printer
  if (config != null) {
    await printer.connect(config);
  } else {
    broadcastStatus('disconnected', 'No printer configured');
  }

  // Handle stop request
  service.on(_evStop).listen((_) async {
    await printer.disconnect();
    await service.stopSelf();
  });

  // Re-read config when printers change (the UI writes to prefs and sends this)
  service.on('reload_config').listen((_) async {
    await prefs.reload();
    config = _loadDefaultPrinter(prefs);
    settings = _loadSettings(prefs);
    if (config != null) {
      await printer.connect(config!);
    }
  });

  // Handle print jobs
  service.on(_evPrint).listen((data) async {
    if (data == null) return;
    await prefs.reload();
    settings = _loadSettings(prefs);

    final path = data['path'] as String?;
    final mimeType = data['mimeType'] as String? ?? '';
    final copies = data['copies'] as int? ?? 1;
    final jobId = data['jobId'] as String? ?? _uuid();

    service.invoke(_evJobUpdate, {
      'id': jobId,
      'status': 'printing',
      'name': path?.split('/').last ?? 'Text',
    });

    try {
      if (!printer.isConnected) {
        // Attempt reconnect
        if (config != null) {
          await printer.connect(config!);
          await Future.delayed(const Duration(seconds: 2));
        }
        if (!printer.isConnected) {
          throw StateError('Printer not connected');
        }
      }

      final effectiveSettings = settings.copyWith(copies: copies);
      List<int> cmd;

      if (mimeType.contains('pdf') ||
          (path != null && path.toLowerCase().endsWith('.pdf'))) {
        final bytes = await File(path!).readAsBytes();
        cmd = await PdfConverter.toEscPos(bytes, effectiveSettings);
      } else if (mimeType.contains('text') ||
          (path != null && path.toLowerCase().endsWith('.txt'))) {
        final text = path != null
            ? await File(path).readAsString()
            : (data['text'] as String? ?? '');
        cmd = PdfConverter.textToEscPos(text, effectiveSettings);
      } else if (data['text'] != null) {
        cmd = PdfConverter.textToEscPos(data['text'] as String, effectiveSettings);
      } else {
        throw UnsupportedError('Unsupported file type: $mimeType');
      }

      await printer.send(cmd);

      service.invoke(_evJobUpdate, {
        'id': jobId,
        'status': 'completed',
        'name': path?.split('/').last ?? 'Text',
      });
      await NotificationService.showPrintComplete(
          path?.split('/').last ?? 'Print job');
    } catch (e) {
      service.invoke(_evJobUpdate, {
        'id': jobId,
        'status': 'failed',
        'error': e.toString(),
        'name': path?.split('/').last ?? 'Text',
      });
      await NotificationService.showPrintError(e.toString());
    }
  });

  // Handle test print request
  service.on(_evTestPrint).listen((_) async {
    await prefs.reload();
    settings = _loadSettings(prefs);
    if (!printer.isConnected) {
      await NotificationService.showPrintError('Printer not connected');
      return;
    }
    try {
      final cmd = EscPosEncoder.testPage(settings.paperWidth.dots);
      await printer.send(cmd);
    } catch (e) {
      await NotificationService.showPrintError('Test print failed: $e');
    }
  });
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

PrinterConfig? _loadDefaultPrinter(SharedPreferences prefs) {
  final list = prefs.getStringList(_kPrinters) ?? [];
  for (final s in list) {
    try {
      final cfg = PrinterConfig.fromJsonString(s);
      if (cfg.isDefault) return cfg;
    } catch (_) {}
  }
  return null;
}

PrintSettings _loadSettings(SharedPreferences prefs) {
  final s = prefs.getString(_kSettings);
  if (s == null) return const PrintSettings();
  try {
    return PrintSettings.fromJsonString(s);
  } catch (_) {
    return const PrintSettings();
  }
}

PrinterStatus _statusFromString(String s) {
  return PrinterStatus.values.firstWhere(
    (e) => e.name == s,
    orElse: () => PrinterStatus.disconnected,
  );
}

int _counter = 0;
String _uuid() {
  _counter++;
  return '${DateTime.now().millisecondsSinceEpoch}_$_counter';
}
