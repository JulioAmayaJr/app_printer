import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../services/printer_service.dart';

class NotificationService {
  static const _statusId = 1;
  static const _jobId = 2;
  static const _channelId = 'printer_status';
  static const _channelName = 'Printer Status';

  static final _plugin = FlutterLocalNotificationsPlugin();

  static Future<void> init() async {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _plugin.initialize(const InitializationSettings(android: android));
    await _ensureChannel();
  }

  static Future<void> _ensureChannel() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: 'Thermal printer connection status',
        importance: Importance.low,
        playSound: false,
        enableVibration: false,
      ),
    );
  }

  static Future<void> updatePrinterStatus(
    PrinterStatus status,
    String printerName,
  ) async {
    final (title, body) = switch (status) {
      PrinterStatus.connected => ('Printer Ready', printerName),
      PrinterStatus.connecting => ('Connecting…', printerName),
      PrinterStatus.printing => ('Printing…', printerName),
      PrinterStatus.disconnected => ('Printer Offline', printerName),
      PrinterStatus.error => ('Printer Error', printerName),
    };

    await _plugin.show(
      _statusId,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: 'Thermal printer connection status',
          importance: Importance.low,
          priority: Priority.low,
          ongoing: true,
          autoCancel: false,
          icon: '@mipmap/ic_launcher',
          styleInformation: const BigTextStyleInformation(''),
        ),
      ),
    );
  }

  static Future<void> showPrintComplete(String jobName) async {
    await _plugin.show(
      _jobId,
      'Print Complete',
      jobName,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          autoCancel: true,
        ),
      ),
    );
  }

  static Future<void> showPrintError(String message) async {
    await _plugin.show(
      _jobId,
      'Print Failed',
      message,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          importance: Importance.high,
          priority: Priority.high,
          autoCancel: true,
        ),
      ),
    );
  }

  static Future<void> cancelStatus() async {
    await _plugin.cancel(_statusId);
  }
}
