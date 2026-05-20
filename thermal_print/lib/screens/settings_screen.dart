import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/print_settings.dart';
import '../models/printer_config.dart';
import '../providers/app_provider.dart';
import 'add_printer_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: const _SettingsBody(),
    );
  }
}

class _SettingsBody extends StatefulWidget {
  const _SettingsBody();

  @override
  State<_SettingsBody> createState() => _SettingsBodyState();
}

class _SettingsBodyState extends State<_SettingsBody> {
  @override
  Widget build(BuildContext context) {
    final p = context.watch<AppProvider>();
    final s = p.settings;

    return ListView(
      children: [
        // ── Printers ──────────────────────────────────────────────
        _SectionHeader('Printers'),
        ...p.printers.map((cfg) => _PrinterTile(cfg: cfg)),
        ListTile(
          leading: const Icon(Icons.add_circle_outline),
          title: const Text('Add printer'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AddPrinterScreen()),
          ),
        ),
        const Divider(),

        // ── Paper ─────────────────────────────────────────────────
        _SectionHeader('Paper'),
        ListTile(
          title: const Text('Paper width'),
          trailing: DropdownButton<PaperWidth>(
            value: s.paperWidth,
            underline: const SizedBox(),
            items: PaperWidth.values
                .map((w) => DropdownMenuItem(value: w, child: Text(w.label)))
                .toList(),
            onChanged: (v) {
              if (v != null) {
                p.updateSettings(s.copyWith(paperWidth: v));
              }
            },
          ),
        ),
        ListTile(
          title: const Text('Font scale'),
          trailing: DropdownButton<FontScale>(
            value: s.fontScale,
            underline: const SizedBox(),
            items: FontScale.values
                .map((f) => DropdownMenuItem(value: f, child: Text(f.label)))
                .toList(),
            onChanged: (v) {
              if (v != null) p.updateSettings(s.copyWith(fontScale: v));
            },
          ),
        ),
        ListTile(
          title: const Text('Copies'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: const Icon(Icons.remove),
                onPressed: s.copies > 1
                    ? () => p.updateSettings(s.copyWith(copies: s.copies - 1))
                    : null,
              ),
              SizedBox(
                width: 28,
                child: Text(
                  '${s.copies}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add),
                onPressed: s.copies < 10
                    ? () => p.updateSettings(s.copyWith(copies: s.copies + 1))
                    : null,
              ),
            ],
          ),
        ),
        const Divider(),

        // ── Print behaviour ───────────────────────────────────────
        _SectionHeader('Behaviour'),
        SwitchListTile(
          title: const Text('Auto-cut after print'),
          subtitle: const Text('Send cut command when job finishes'),
          value: s.autoCut,
          onChanged: (v) => p.updateSettings(s.copyWith(autoCut: v)),
        ),
        SwitchListTile(
          title: const Text('Silent auto-print'),
          subtitle: const Text(
              'Print immediately when a file is shared to this app'),
          value: s.autoPrint,
          onChanged: (v) => p.updateSettings(s.copyWith(autoPrint: v)),
        ),
        const Divider(),

        // ── Margins ───────────────────────────────────────────────
        _SectionHeader('Margins (mm)'),
        _MarginTile(
          label: 'Top',
          value: s.marginTopMm,
          onChanged: (v) => p.updateSettings(s.copyWith(marginTopMm: v)),
        ),
        _MarginTile(
          label: 'Bottom',
          value: s.marginBottomMm,
          onChanged: (v) => p.updateSettings(s.copyWith(marginBottomMm: v)),
        ),
        _MarginTile(
          label: 'Left',
          value: s.marginLeftMm,
          onChanged: (v) => p.updateSettings(s.copyWith(marginLeftMm: v)),
        ),
        _MarginTile(
          label: 'Right',
          value: s.marginRightMm,
          onChanged: (v) => p.updateSettings(s.copyWith(marginRightMm: v)),
        ),
        const SizedBox(height: 32),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        title.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              letterSpacing: 1.2,
            ),
      ),
    );
  }
}

class _PrinterTile extends StatelessWidget {
  final PrinterConfig cfg;
  const _PrinterTile({required this.cfg});

  @override
  Widget build(BuildContext context) {
    final p = context.read<AppProvider>();
    return ListTile(
      leading: Icon(
        cfg.type == PrinterType.network ? Icons.lan_outlined : Icons.bluetooth,
      ),
      title: Text(cfg.name),
      subtitle: Text(
        cfg.type == PrinterType.network
            ? '${cfg.host}:${cfg.port}'
            : cfg.bluetoothAddress ?? 'Bluetooth',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (cfg.isDefault)
            Chip(
              label: const Text('Default'),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: EdgeInsets.zero,
            )
          else
            TextButton(
              onPressed: () => p.setDefaultPrinter(cfg.id),
              child: const Text('Set default'),
            ),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'edit') {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AddPrinterScreen(existing: cfg),
                  ),
                );
              } else if (v == 'delete') {
                _confirmDelete(context, p);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit')),
              PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context, AppProvider p) {
    showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete printer?'),
        content: Text('Remove "${cfg.name}" from the list?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    ).then((confirmed) {
      if (confirmed == true) p.removePrinter(cfg.id);
    });
  }
}

class _MarginTile extends StatelessWidget {
  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  const _MarginTile({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(label),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.remove),
            onPressed:
                value > 0 ? () => onChanged((value - 1).clamp(0, 30)) : null,
          ),
          SizedBox(
            width: 32,
            child: Text(
              value.toStringAsFixed(0),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () => onChanged((value + 1).clamp(0, 30)),
          ),
        ],
      ),
    );
  }
}
