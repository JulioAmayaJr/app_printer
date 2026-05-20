import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/print_job.dart';
import '../providers/app_provider.dart';
import '../widgets/job_tile.dart';

class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.watch<AppProvider>();
    final jobs = p.jobs.reversed.toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Print Queue'),
        actions: [
          if (jobs.any(
            (j) =>
                j.status == JobStatus.completed ||
                j.status == JobStatus.failed,
          ))
            TextButton.icon(
              onPressed: () => context.read<AppProvider>().clearCompleted(),
              icon: const Icon(Icons.clear_all),
              label: const Text('Clear done'),
            ),
        ],
      ),
      body: jobs.isEmpty
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.inbox_outlined, size: 64, color: Colors.grey),
                  SizedBox(height: 16),
                  Text('No print jobs yet'),
                ],
              ),
            )
          : ListView.separated(
              itemCount: jobs.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, indent: 72),
              itemBuilder: (ctx, i) => JobTile(job: jobs[i]),
            ),
    );
  }
}
