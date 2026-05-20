import 'dart:async';
import 'dart:io';
import '../models/printer_config.dart';

enum PrinterStatus { disconnected, connecting, connected, printing, error }

/// Manages a TCP socket connection to a network thermal printer.
/// Auto-reconnects every [reconnectDelay] seconds when the connection drops.
class PrinterService {
  static const Duration reconnectDelay = Duration(seconds: 5);
  static const Duration connectTimeout = Duration(seconds: 8);
  static const Duration sendTimeout = Duration(seconds: 30);

  PrinterConfig? _config;
  Socket? _socket;
  Timer? _reconnectTimer;
  bool _disposed = false;

  final _statusController = StreamController<PrinterStatus>.broadcast();
  PrinterStatus _status = PrinterStatus.disconnected;

  Stream<PrinterStatus> get statusStream => _statusController.stream;
  PrinterStatus get status => _status;
  bool get isConnected => _status == PrinterStatus.connected;

  void _setStatus(PrinterStatus s) {
    _status = s;
    if (!_statusController.isClosed) {
      _statusController.add(s);
    }
  }

  /// Connect to the given printer config.
  Future<void> connect(PrinterConfig config) async {
    _config = config;
    _reconnectTimer?.cancel();
    await _doConnect();
  }

  Future<void> _doConnect() async {
    if (_disposed || _config == null) return;
    if (_config!.type != PrinterType.network) return;

    final host = _config!.host;
    final port = _config!.port;
    if (host == null || host.isEmpty) return;

    _setStatus(PrinterStatus.connecting);
    try {
      _socket?.destroy();
      _socket = await Socket.connect(
        host,
        port,
        timeout: connectTimeout,
      );
      _socket!.setOption(SocketOption.tcpNoDelay, true);

      // Listen for disconnection
      _socket!.listen(
        (_) {}, // data from printer (usually nothing)
        onError: (_) => _handleDisconnect(),
        onDone: _handleDisconnect,
        cancelOnError: true,
      );

      _setStatus(PrinterStatus.connected);
    } catch (e) {
      _setStatus(PrinterStatus.error);
      _scheduleReconnect();
    }
  }

  void _handleDisconnect() {
    if (_disposed) return;
    _socket?.destroy();
    _socket = null;
    _setStatus(PrinterStatus.disconnected);
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_disposed || _config == null) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(reconnectDelay, _doConnect);
  }

  /// Send raw ESC/POS bytes to the printer.
  Future<void> send(List<int> data) async {
    if (!isConnected || _socket == null) {
      throw StateError('Printer not connected');
    }
    _setStatus(PrinterStatus.printing);
    try {
      _socket!.add(data);
      await _socket!.flush().timeout(sendTimeout);
      _setStatus(PrinterStatus.connected);
    } catch (e) {
      _handleDisconnect();
      rethrow;
    }
  }

  Future<void> disconnect() async {
    _reconnectTimer?.cancel();
    _config = null;
    try {
      await _socket?.close();
    } catch (_) {}
    _socket?.destroy();
    _socket = null;
    _setStatus(PrinterStatus.disconnected);
  }

  /// Test the connection by attempting to connect and immediately disconnecting.
  static Future<bool> testConnection(String host, int port) async {
    try {
      final socket = await Socket.connect(
        host,
        port,
        timeout: const Duration(seconds: 5),
      );
      await socket.close();
      socket.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  void dispose() {
    _disposed = true;
    _reconnectTimer?.cancel();
    _socket?.destroy();
    _statusController.close();
  }
}
