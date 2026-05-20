import 'package:shared_preferences/shared_preferences.dart';
import '../models/print_job.dart';
import '../models/print_settings.dart';
import '../models/printer_config.dart';

const _kPrinters = 'printers';
const _kSettings = 'print_settings';
const _kJobs = 'print_jobs';

class StorageService {
  static late SharedPreferences _prefs;

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  // -- Printers --

  static List<PrinterConfig> loadPrinters() {
    final list = _prefs.getStringList(_kPrinters) ?? [];
    return list
        .map((s) {
          try {
            return PrinterConfig.fromJsonString(s);
          } catch (_) {
            return null;
          }
        })
        .whereType<PrinterConfig>()
        .toList();
  }

  static Future<void> savePrinters(List<PrinterConfig> configs) async {
    final list = configs.map((c) => c.toJsonString()).toList();
    await _prefs.setStringList(_kPrinters, list);
  }

  // -- Settings --

  static PrintSettings loadSettings() {
    final s = _prefs.getString(_kSettings);
    if (s == null) return const PrintSettings();
    try {
      return PrintSettings.fromJsonString(s);
    } catch (_) {
      return const PrintSettings();
    }
  }

  static Future<void> saveSettings(PrintSettings settings) async {
    await _prefs.setString(_kSettings, settings.toJsonString());
  }

  // -- Jobs --

  static List<PrintJob> loadJobs() {
    final list = _prefs.getStringList(_kJobs) ?? [];
    return list
        .map((s) {
          try {
            return PrintJob.fromJsonString(s);
          } catch (_) {
            return null;
          }
        })
        .whereType<PrintJob>()
        .toList();
  }

  static Future<void> saveJobs(List<PrintJob> jobs) async {
    // Keep only last 50 jobs
    final trimmed = jobs.length > 50 ? jobs.sublist(jobs.length - 50) : jobs;
    final list = trimmed.map((j) => j.toJsonString()).toList();
    await _prefs.setStringList(_kJobs, list);
  }
}
