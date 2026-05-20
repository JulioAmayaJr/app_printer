import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';

class PrinterStatusCard extends StatelessWidget {
  const PrinterStatusCard({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.watch<AppProvider>();
    final status = p.printerStatus;
    final name = p.printerName;
    final (color, icon, label) = _statusInfo(status, context);

    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 26),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: color),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  (Color, IconData, String) _statusInfo(String status, BuildContext ctx) {
    final cs = Theme.of(ctx).colorScheme;
    return switch (status) {
      'connected' => (Colors.green, Icons.print, 'Connected'),
      'connecting' => (Colors.orange, Icons.sync, 'Connecting…'),
      'printing' => (cs.primary, Icons.print_rounded, 'Printing…'),
      'error' => (cs.error, Icons.error_outline, 'Error'),
      _ => (Colors.grey, Icons.print_disabled, 'Disconnected'),
    };
  }
}
