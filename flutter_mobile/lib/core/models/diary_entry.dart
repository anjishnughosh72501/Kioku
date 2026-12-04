class DiaryEntry {
  final String id;
  final String albumId;
  final String kind; // 'image' | 'video'
  final String mime;
  final String fileName;
  final int sizeBytes;
  final String mediaPath; // relative to Kioku folder
  final String? thumbPath; // relative to Kioku folder
  final String? diaryDate; // 'YYYY-MM-DD'
  final DateTime? capturedAt;
  final DateTime addedAt;
  final String? caption; // decrypted
  final String? story; // decrypted
  final bool needsDetails;
  final bool captionDecryptFailed;
  final bool storyDecryptFailed;

  const DiaryEntry({
    required this.id,
    required this.albumId,
    required this.kind,
    required this.mime,
    required this.fileName,
    required this.sizeBytes,
    required this.mediaPath,
    this.thumbPath,
    this.diaryDate,
    this.capturedAt,
    required this.addedAt,
    this.caption,
    this.story,
    this.needsDetails = false,
    this.captionDecryptFailed = false,
    this.storyDecryptFailed = false,
  });

  bool get hasDecryptError => captionDecryptFailed || storyDecryptFailed;

  DateTime? get diaryDateTime {
    if (diaryDate == null) return null;
    return DateTime.tryParse(diaryDate!);
  }

  DateTime? get datedDate => diaryDateTime ?? capturedAt;

  bool get isUndated => datedDate == null;

  DateTime get effectiveDate => datedDate ?? addedAt;

  bool get hasStory => story != null && story!.trim().isNotEmpty;

  bool get isVideo => kind == 'video' || mime.startsWith('video/');

  DiaryEntry copyWith({
    String? id,
    String? albumId,
    String? kind,
    String? mime,
    String? fileName,
    int? sizeBytes,
    String? mediaPath,
    String? thumbPath,
    String? diaryDate,
    DateTime? capturedAt,
    DateTime? addedAt,
    String? caption,
    String? story,
    bool? needsDetails,
    bool? captionDecryptFailed,
    bool? storyDecryptFailed,
  }) {
    return DiaryEntry(
      id: id ?? this.id,
      albumId: albumId ?? this.albumId,
      kind: kind ?? this.kind,
      mime: mime ?? this.mime,
      fileName: fileName ?? this.fileName,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      mediaPath: mediaPath ?? this.mediaPath,
      thumbPath: thumbPath ?? this.thumbPath,
      diaryDate: diaryDate ?? this.diaryDate,
      capturedAt: capturedAt ?? this.capturedAt,
      addedAt: addedAt ?? this.addedAt,
      caption: caption ?? this.caption,
      story: story ?? this.story,
      needsDetails: needsDetails ?? this.needsDetails,
      captionDecryptFailed: captionDecryptFailed ?? this.captionDecryptFailed,
      storyDecryptFailed: storyDecryptFailed ?? this.storyDecryptFailed,
    );
  }
}
