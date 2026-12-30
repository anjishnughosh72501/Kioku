/// Repository interface for logical libraries and membership (local-first).
library;

import '../models/library_models.dart';

abstract interface class LibraryRepository {
  static const String personalLibraryId = 'local_personal';

  Future<Library> ensurePersonalLibrary({String ownerUserId = 'local_user'});
  Stream<List<Library>> watchLibraries({bool includeDeleted = false});
  Future<Library?> getLibrary(String libraryId);
  Future<Library> createLibrary({
    required String name,
    required String ownerUserId,
    bool isPersonal = false,
  });
  Future<void> renameLibrary(String libraryId, String newName);
  Future<void> tombstoneLibrary(String libraryId);

  Future<List<LibraryMember>> getMembers(String libraryId);
  Future<void> upsertMember(LibraryMember member);
  Future<void> removeMember(String libraryId, String userId);
}
