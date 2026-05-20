import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:uuid/uuid.dart';

import '../models/print_job.dart';
import '../models/print_settings.dart';
import '../models/printer_config.dart';
import '../services/background_service.dart';
import '../services/storage_service.dart';

class AppProvider extends ChangeNotifier {
  static const _uuid = Uuid();

  List<PrinterConfig> _printers = [];
  PrintSettings _settings = const PrintSettings();
  List<PrintJob> _jobs = [];
  String _printerStatus = 'disconnected';
  String _printerName = 'No printer';

  StreamSubscription? _statusSub;
  StreamSubscription? _jobSub;

  List<PrinterConfig> get printers => _printers;
  PrintSettings get settings => _settings;
  List<PrintJob> get jobs => _jobs;
  String get printerStatus => _printerStatus;
  String get printerName => _printerName;
  PrinterConfig? get defaultPrinter =>
      _printers.where((p) => p.isDefault).firstOrNull;

  AppProvider() {
    _load();
    _listenToService();
  }

  Future<void> _load() async {
    await StorageService.init();
    _printers = StorageService.loadPrinters();
    _settings = StorageService.loadSettings();
    _jobs = StorageService.loadJobs();
    notifyListeners();
  }

  void _listenToService() {
    _statusSub = AppBackgroundService.statusStream.listen((data) {
      if (data == null) return;
      _printerStatus = data['status'] as String? ?? 'disconnected';
      _printerName = data['name'] as String? ?? 'Unknown';
      notifyListeners();
    });

    _jobSub = AppBackgroundService.jobStream.listen((data) {
      if (data == null) return;
      _applyJobUpdate(data);
    });
  }

  void _applyJobUpdate(Map<String, dynamic> data) {
    final id = data['id'] as String?;
    final statusStr = data['status'] as String?;
    final name = data['name'] as String?;
    final error = data['error'] as String?;
    if (id == null || statusStr == null) return;

    final status = JobStatus.values.firstWhere(
      (e) => e.name == statusStr,
      orElse: () => JobStatus.pending,
    );

    final idx = _jobs.indexWhere((j) => j.id == id);
    if (idx >= 0) {
      _jobs[idx] = _jobs[idx].copyWith(
        status: status,
        errorMessage: error,
        completedAt: status == JobStatus.completed || status == JobStatus.failed
            ? DateTime.now()
            : null,
      );
    } else {
      _jobs.add(PrintJob(
        id: id,
        type: JobType.pdf,
        filePath: name,
        status: status,
        errorMessage: error,
        createdAt: DateTime.now(),
      ));
    }

    StorageService.saveJobs(_jobs);
    notifyListeners();
  }

  // -- Printer management --

  Future<void> addPrinter(PrinterConfig config) async {
    if (_printers.isEmpty) {
      config = config.copyWith(isDefault: true);
    }
    _printers.add(config);
    await _savePrinters();
  }

  Future<void> updatePrinter(PrinterConfig config) async {
    final idx = _printers.indexWhere((p) => p.id == config.id);
    if (idx < 0) return;
    _printers[idx] = config;
    await _savePrinters();
  }

  Future<void> removePrinter(String id) async {
    _printers.removeWhere((p) => p.id == id);
    // If removed was default, set first as default
    if (_printers.isNotEmpty && !_printers.any((p) => p.isDefault)) {
      _printers[0] = _printers[0].copyWith(isDefault: true);
    }
    await _savePrinters();
  }

  Future<void> setDefaultPrinter(String id) async {
    _printers = _printers
        .map((p) => p.copyWith(isDefault: p.id == id))
        .toList();
    await _savePrinters();
  }

  Future<void> _savePrinters() async {
    await StorageService.savePrinters(_printers);
    // Tell background service to reload
    FlutterBackgroundService().invoke('reload_config', {});
    notifyListeners();
  }

  // -- Settings --

  Future<void> updateSettings(PrintSettings s) async {
    _settings = s;
    await StorageService.saveSettings(s);
    FlutterBackgroundService().invoke('reload_config', {});
    notifyListeners();
  }

  // -- Print jobs --

  Future<String> enqueuePrintJob({
    required String path,
    required String mimeType,
    int? copies,
  }) async {
    final id = _uuid.v4();
    final job = PrintJob(
      id: id,
      type: mimeType.contains('pdf') ? JobType.pdf : JobType.text,
      filePath: path,
      status: JobStatus.pending,
      createdAt: DateTime.now(),
      copies: copies ?? _settings.copies,
    );
    _jobs.add(job);
    await StorageService.saveJobs(_jobs);
    notifyListeners();

    AppBackgroundService.sendPrintJob(
      path: path,
      mimeType: mimeType,
      copies: copies ?? _settings.copies,
    );

    return id;
  }

  Future<void> clearCompleted() async {
    _jobs.removeWhere(
      (j) => j.status == JobStatus.completed || j.status == JobStatus.failed,
    );
    await StorageService.saveJobs(_jobs);
    notifyListeners();
  }

  @override
  void dispose() {
    _statusSub?.cancel();
    _jobSub?.cancel();
    super.dispose();
  }
}
