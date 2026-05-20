import 'dart:convert';

enum JobType { pdf, text }

enum JobStatus { pending, printing, completed, failed }

class PrintJob {
  final String id;
  final JobType type;
  final String? filePath;
  final String? text;
  final JobStatus status;
  final String? errorMessage;
  final DateTime createdAt;
  final DateTime? completedAt;
  final int copies;

  const PrintJob({
    required this.id,
    required this.type,
    this.filePath,
    this.text,
    this.status = JobStatus.pending,
    this.errorMessage,
    required this.createdAt,
    this.completedAt,
    this.copies = 1,
  });

  PrintJob copyWith({
    String? id,
    JobType? type,
    String? filePath,
    String? text,
    JobStatus? status,
    String? errorMessage,
    DateTime? createdAt,
    DateTime? completedAt,
    int? copies,
  }) {
    return PrintJob(
      id: id ?? this.id,
      type: type ?? this.type,
      filePath: filePath ?? this.filePath,
      text: text ?? this.text,
      status: status ?? this.status,
      errorMessage: errorMessage ?? this.errorMessage,
      createdAt: createdAt ?? this.createdAt,
      completedAt: completedAt ?? this.completedAt,
      copies: copies ?? this.copies,
    );
  }

  String get displayName {
    if (filePath != null) {
      return filePath!.split('/').last.split('\\').last;
    }
    if (text != null && text!.isNotEmpty) {
      return text!.length > 40 ? '${text!.substring(0, 40)}…' : text!;
    }
    return 'Print job';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'filePath': filePath,
        'text': text,
        'status': status.name,
        'errorMessage': errorMessage,
        'createdAt': createdAt.toIso8601String(),
        'completedAt': completedAt?.toIso8601String(),
        'copies': copies,
      };

  factory PrintJob.fromJson(Map<String, dynamic> json) => PrintJob(
        id: json['id'] as String,
        type: JobType.values.firstWhere(
          (e) => e.name == json['type'],
          orElse: () => JobType.pdf,
        ),
        filePath: json['filePath'] as String?,
        text: json['text'] as String?,
        status: JobStatus.values.firstWhere(
          (e) => e.name == json['status'],
          orElse: () => JobStatus.pending,
        ),
        errorMessage: json['errorMessage'] as String?,
        createdAt: DateTime.parse(json['createdAt'] as String),
        completedAt: json['completedAt'] != null
            ? DateTime.parse(json['completedAt'] as String)
            : null,
        copies: json['copies'] as int? ?? 1,
      );

  String toJsonString() => jsonEncode(toJson());

  factory PrintJob.fromJsonString(String s) =>
      PrintJob.fromJson(jsonDecode(s) as Map<String, dynamic>);
}
