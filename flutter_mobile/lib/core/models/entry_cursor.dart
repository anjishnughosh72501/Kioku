import 'diary_entry.dart';

class EntryCursor {
  final String effectiveDateString;
  final DateTime addedAt;
  final String id;

  const EntryCursor({
    required this.effectiveDateString,
    required this.addedAt,
    required this.id,
  });

  factory EntryCursor.fromEntry(DiaryEntry entry) {
    final y = entry.effectiveDate.year.toString().padLeft(4, '0');
    final m = entry.effectiveDate.month.toString().padLeft(2, '0');
    final d = entry.effectiveDate.day.toString().padLeft(2, '0');
    return EntryCursor(
      effectiveDateString: '$y-$m-$d',
      addedAt: entry.addedAt,
      id: entry.id,
    );
  }
}
