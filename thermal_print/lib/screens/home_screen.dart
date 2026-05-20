import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/print_job.dart';
import '../providers/app_provider.dart';
import '../services/background_service.dart';
import '../widgets/job_tile.dart';
import '../widgets/status_card.dart';
import 'add_printer_screen.dart';
import 'queue_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.watch<AppProvider>();
    final recentJobs = p.jobs.reversed
        .take(3)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Thermal Print'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {},
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Printer status
            const PrinterStatusCard(),
            const SizedBox(height: 16),

            // Action buttons
            Row(
              children: [
                Expanded(
                  child: _ActionButton(
                    icon: Icons.print_outlined,
                    label: 'Test Print',
                    onTap: () => _testPrint(context),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ActionButton(
                    icon: Icons.add_circle_outline,
                    label: 'Add Printer',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const AddPrinterScreen()),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // No printer configured
            if (p.printers.isEmpty)
              _EmptyPrinterBanner(
                onAdd: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AddPrinterScreen()),
                ),
              ),

            // Recent jobs
            if (p.jobs.isNotEmpty) ...[
              Row(
                children: [
                  Text(
                    'Recent Jobs',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const QueueScreen()),
                    ),
                    child: const Text('See all'),
                  ),
                ],
              ),
              Card(
                child: Column(
                  children: recentJobs
                      .map((j) => JobTile(job: j))
                      .toList(),
                ),
              ),
            ],

            // Pending jobs indicator
            if (p.jobs.any((j) => j.status == JobStatus.pending)) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
              const SizedBox(height: 4),
              Text(
                'Printing in progress…',
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _testPrint(BuildContext context) {
    AppBackgroundService.requestTestPrint();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Test page sent to printer')),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 14),
      ),
    );
  }
}

class _EmptyPrinterBanner extends StatelessWidget {
  final VoidCallback onAdd;
  const _EmptyPrinterBanner({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(
              Icons.print_disabled_outlined,
              size: 48,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              'No printer configured',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            const Text(
              'Add a network or Bluetooth printer to start printing.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: const Text('Add Printer'),
            ),
          ],
        ),
      ),
    );
  }
}
