import 'diary_entry.dart';

class ImportProgress {
  final int completed;
  final int total;
  final int failed;
  final DiaryEntry? currentEntry;
  final String? currentFileName;
  final bool isDone;
  final List<String> failedFiles;

  const ImportProgress({
    required this.completed,
    required this.total,
    this.failed = 0,
    this.currentEntry,
    this.currentFileName,
    this.isDone = false,
    this.failedFiles = const [],
  });

  double get progress => total > 0 ? (completed + failed) / total : 0.0;
}
