/// Domain models for download preferences and local storage usage breakdowns.
library;

enum DownloadQualityPolicy {
  alwaysAsk('ALWAYS_ASK', 'Always ask'),
  preferLow('PREFER_LOW', 'Prefer low quality'),
  preferRegular('PREFER_REGULAR', 'Prefer regular quality'),
  disabled('DISABLED', 'Disable automatic downloading');

  final String wireValue;
  final String label;

  const DownloadQualityPolicy(this.wireValue, this.label);

  static DownloadQualityPolicy fromWire(String raw) {
    return DownloadQualityPolicy.values.firstWhere(
      (p) => p.wireValue == raw.toUpperCase(),
      orElse: () => DownloadQualityPolicy.alwaysAsk,
    );
  }
}

class DownloadPreferences {
  final String scope; // 'global' or 'library:<id>'
  final DownloadQualityPolicy defaultQuality;
  final bool autoDownloadLow;
  final bool wifiOnly;

  const DownloadPreferences({
    this.scope = 'global',
    this.defaultQuality = DownloadQualityPolicy.alwaysAsk,
    this.autoDownloadLow = false,
    this.wifiOnly = true,
  });

  DownloadPreferences copyWith({
    String? scope,
    DownloadQualityPolicy? defaultQuality,
    bool? autoDownloadLow,
    bool? wifiOnly,
  }) {
    return DownloadPreferences(
      scope: scope ?? this.scope,
      defaultQuality: defaultQuality ?? this.defaultQuality,
      autoDownloadLow: autoDownloadLow ?? this.autoDownloadLow,
      wifiOnly: wifiOnly ?? this.wifiOnly,
    );
  }
}

class StorageBreakdown {
  final int originalsBytes;
  final int regularBytes;
  final int lowBytes;
  final int thumbsBytes;
  final int tempTransfersBytes;
  final int legacyVaultBytes;
  final Map<String, int> bytesByLibrary;

  const StorageBreakdown({
    this.originalsBytes = 0,
    this.regularBytes = 0,
    this.lowBytes = 0,
    this.thumbsBytes = 0,
    this.tempTransfersBytes = 0,
    this.legacyVaultBytes = 0,
    this.bytesByLibrary = const {},
  });

  int get totalBytes =>
      originalsBytes +
      regularBytes +
      lowBytes +
      thumbsBytes +
      tempTransfersBytes +
      legacyVaultBytes;
}
