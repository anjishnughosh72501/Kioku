/// Domain models for append-only shared library synchronisation operations.
library;

enum SyncOperationType {
  libraryCreated('LIBRARY_CREATED'),
  memberAdded('MEMBER_ADDED'),
  memberRemoved('MEMBER_REMOVED'),
  mediaAdded('MEDIA_ADDED'),
  mediaDeleted('MEDIA_DELETED'),
  albumCreated('ALBUM_CREATED'),
  albumUpdated('ALBUM_UPDATED'),
  captionUpdated('CAPTION_UPDATED');

  final String wireValue;
  const SyncOperationType(this.wireValue);

  static SyncOperationType fromWire(String raw) {
    return SyncOperationType.values.firstWhere(
      (t) => t.wireValue == raw.toUpperCase(),
      orElse: () => SyncOperationType.captionUpdated,
    );
  }
}

class SyncOperation {
  final String opId;
  final String libraryId;
  final String userId;
  final String deviceId;
  final SyncOperationType opType;
  final String payloadJson; // encrypted when transmitted/stored for shared libraries
  final DateTime createdAt;
  final String? parentOpId;
  final DateTime? syncedAt;

  const SyncOperation({
    required this.opId,
    required this.libraryId,
    required this.userId,
    required this.deviceId,
    required this.opType,
    required this.payloadJson,
    required this.createdAt,
    this.parentOpId,
    this.syncedAt,
  });

  bool get isSynced => syncedAt != null;
}
