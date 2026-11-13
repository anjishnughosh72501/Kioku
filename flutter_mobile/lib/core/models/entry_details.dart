class EntryDetails {
  final DateTime? date; // day only, nullable
  final String? caption; // up to 500 characters
  final String? story; // up to 20,000 characters

  const EntryDetails({
    this.date,
    this.caption,
    this.story,
  });

  String? get diaryDateString {
    if (date == null) return null;
    final y = date!.year.toString().padLeft(4, '0');
    final m = date!.month.toString().padLeft(2, '0');
    final d = date!.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  EntryDetails copyWith({
    DateTime? date,
    String? caption,
    String? story,
  }) {
    return EntryDetails(
      date: date ?? this.date,
      caption: caption ?? this.caption,
      story: story ?? this.story,
    );
  }
}
