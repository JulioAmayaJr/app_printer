import 'package:flutter/material.dart';
import '../models/print_job.dart';

class JobTile extends StatelessWidget {
  final PrintJob job;
  const JobTile({super.key, required this.job});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (color, icon) = _statusStyle(job.status, cs);

    return ListTile(
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          job.type == JobType.pdf ? Icons.picture_as_pdf : Icons.text_snippet,
          color: color,
          size: 22,
        ),
      ),
      title: Text(
        job.displayName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w500),
      ),
      subtitle: Text(
        _statusLabel(job),
        style: TextStyle(color: color, fontSize: 12),
      ),
      trailing: job.status == JobStatus.printing
          ? SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: cs.primary,
              ),
            )
          : Icon(icon, color: color, size: 20),
    );
  }

  String _statusLabel(PrintJob job) {
    return switch (job.status) {
      JobStatus.pending => 'Waiting…',
      JobStatus.printing => 'Printing…',
      JobStatus.completed => _timeAgo(job.completedAt ?? job.createdAt),
      JobStatus.failed => job.errorMessage ?? 'Failed',
    };
  }

  (Color, IconData) _statusStyle(JobStatus s, ColorScheme cs) {
    return switch (s) {
      JobStatus.pending => (Colors.orange, Icons.schedule),
      JobStatus.printing => (cs.primary, Icons.print),
      JobStatus.completed => (Colors.green, Icons.check_circle_outline),
      JobStatus.failed => (cs.error, Icons.error_outline),
    };
  }

  String _timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}
