import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../models/printer_config.dart';
import '../providers/app_provider.dart';
import '../services/discovery_service.dart';
import '../services/printer_service.dart';

class AddPrinterScreen extends StatefulWidget {
  final PrinterConfig? existing;
  const AddPrinterScreen({super.key, this.existing});

  @override
  State<AddPrinterScreen> createState() => _AddPrinterScreenState();
}

class _AddPrinterScreenState extends State<AddPrinterScreen> {
  static const _uuid = Uuid();

  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _hostCtrl = TextEditingController();
  final _portCtrl = TextEditingController(text: '9100');

  PrinterType _type = PrinterType.network;
  bool _isDefault = false;
  bool _testing = false;
  String? _testResult;

  // Discovery
  bool _scanning = false;
  final List<String> _discovered = [];
  DiscoveryService? _discovery;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _nameCtrl.text = e.name;
      _hostCtrl.text = e.host ?? '';
      _portCtrl.text = e.port.toString();
      _type = e.type;
      _isDefault = e.isDefault;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _hostCtrl.dispose();
    _portCtrl.dispose();
    _discovery?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(isEdit ? 'Edit Printer' : 'Add Printer'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Printer type selector
            SegmentedButton<PrinterType>(
              segments: const [
                ButtonSegment(
                  value: PrinterType.network,
                  label: Text('Network (TCP)'),
                  icon: Icon(Icons.lan_outlined),
                ),
                ButtonSegment(
                  value: PrinterType.bluetooth,
                  label: Text('Bluetooth'),
                  icon: Icon(Icons.bluetooth),
                ),
              ],
              selected: {_type},
              onSelectionChanged: (s) => setState(() => _type = s.first),
            ),
            const SizedBox(height: 20),

            TextFormField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Printer name',
                hintText: 'e.g. Kitchen Printer',
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  v == null || v.trim().isEmpty ? 'Required' : null,
            ),
            const SizedBox(height: 16),

            if (_type == PrinterType.network) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      controller: _hostCtrl,
                      decoration: const InputDecoration(
                        labelText: 'IP Address',
                        hintText: '192.168.1.100',
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.number,
                      validator: (v) =>
                          v == null || v.trim().isEmpty ? 'Required' : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 1,
                    child: TextFormField(
                      controller: _portCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Port',
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      validator: (v) {
                        final n = int.tryParse(v ?? '');
                        if (n == null || n < 1 || n > 65535) return 'Invalid';
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Auto-discover section
              OutlinedButton.icon(
                onPressed: _scanning ? null : _startScan,
                icon: _scanning
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.search),
                label: Text(_scanning ? 'Scanning…' : 'Scan Network'),
              ),

              if (_discovered.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Found printers:',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                ..._discovered.map(
                  (ip) => ListTile(
                    dense: true,
                    leading: const Icon(Icons.print_outlined, size: 20),
                    title: Text(ip),
                    trailing: TextButton(
                      onPressed: () {
                        _hostCtrl.text = ip;
                        if (_nameCtrl.text.isEmpty) {
                          _nameCtrl.text = 'Printer ($ip)';
                        }
                      },
                      child: const Text('Use'),
                    ),
                  ),
                ),
              ],
            ] else ...[
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Bluetooth SPP printing requires pairing the device '
                          'first via Android Settings → Bluetooth.',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: 16),
            SwitchListTile(
              value: _isDefault,
              onChanged: (v) => setState(() => _isDefault = v),
              title: const Text('Set as default printer'),
              subtitle: const Text('Used for automatic silent printing'),
            ),
            const Divider(height: 32),

            // Test connection
            if (_type == PrinterType.network) ...[
              OutlinedButton.icon(
                onPressed: _testing ? null : _testConnection,
                icon: _testing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.network_check),
                label: const Text('Test Connection'),
              ),
              if (_testResult != null) ...[
                const SizedBox(height: 8),
                Text(
                  _testResult!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _testResult!.startsWith('OK')
                        ? Colors.green
                        : Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 16),
            ],

            FilledButton(
              onPressed: _save,
              child: Text(isEdit ? 'Save Changes' : 'Add Printer'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _startScan() async {
    setState(() {
      _scanning = true;
      _discovered.clear();
    });
    _discovery?.dispose();
    _discovery = DiscoveryService();
    _discovery!.foundStream.listen((ip) {
      if (mounted) setState(() => _discovered.add(ip));
    });
    await _discovery!.startScan();
    if (mounted) setState(() => _scanning = false);
  }

  Future<void> _testConnection() async {
    if (_hostCtrl.text.trim().isEmpty) {
      setState(() => _testResult = 'Enter an IP address first');
      return;
    }
    setState(() {
      _testing = true;
      _testResult = null;
    });
    final host = _hostCtrl.text.trim();
    final port = int.tryParse(_portCtrl.text) ?? 9100;
    final ok = await PrinterService.testConnection(host, port);
    if (mounted) {
      setState(() {
        _testing = false;
        _testResult = ok ? 'OK — Printer reachable at $host:$port' : 'Failed — Cannot reach $host:$port';
      });
    }
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final provider = context.read<AppProvider>();
    final config = PrinterConfig(
      id: widget.existing?.id ?? _uuid.v4(),
      name: _nameCtrl.text.trim(),
      type: _type,
      host: _type == PrinterType.network ? _hostCtrl.text.trim() : null,
      port: int.tryParse(_portCtrl.text) ?? 9100,
      isDefault: _isDefault,
    );
    if (widget.existing != null) {
      provider.updatePrinter(config);
    } else {
      provider.addPrinter(config);
    }
    Navigator.pop(context);
  }
}
