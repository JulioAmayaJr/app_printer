import 'dart:async';
import 'dart:io';
import 'package:network_info_plus/network_info_plus.dart';

/// Scans the local subnet for devices listening on port 9100 (thermal printers).
class DiscoveryService {
  static const int printerPort = 9100;
  static const Duration scanTimeout = Duration(seconds: 2);
  static const Duration connectTimeout = Duration(milliseconds: 500);

  bool _running = false;
  final _found = StreamController<String>.broadcast();

  Stream<String> get foundStream => _found.stream;

  Future<void> startScan() async {
    if (_running) return;
    _running = true;

    final subnet = await _getSubnet();
    if (subnet == null) {
      _running = false;
      return;
    }

    final futures = <Future>[];
    for (int i = 1; i <= 254; i++) {
      final host = '$subnet.$i';
      futures.add(_probe(host));
    }

    await Future.wait(futures);
    _running = false;
  }

  void stop() {
    _running = false;
  }

  Future<void> _probe(String host) async {
    if (!_running) return;
    try {
      final socket = await Socket.connect(
        host,
        printerPort,
        timeout: connectTimeout,
      );
      socket.destroy();
      if (_running && !_found.isClosed) {
        _found.add(host);
      }
    } catch (_) {
      // Not a printer or not reachable
    }
  }

  static Future<String?> _getSubnet() async {
    try {
      final info = NetworkInfo();
      final ip = await info.getWifiIP();
      if (ip == null) return null;
      final parts = ip.split('.');
      if (parts.length != 4) return null;
      return '${parts[0]}.${parts[1]}.${parts[2]}';
    } catch (_) {
      return null;
    }
  }

  static Future<bool> isReachable(String host, int port) async {
    try {
      final socket = await Socket.connect(
        host,
        port,
        timeout: const Duration(seconds: 3),
      );
      socket.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  void dispose() {
    _running = false;
    _found.close();
  }
}
