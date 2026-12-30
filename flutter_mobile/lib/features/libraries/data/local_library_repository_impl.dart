/// Drift-backed local implementation of [LibraryRepository].
library;

import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:drift/drift.dart';

import '../../../core/crypto/crypto_core.dart';
import '../../../core/crypto/key_store.dart';
import '../../../core/database/database.dart';
import '../domain/models/library_models.dart';
import '../domain/repositories/library_repository.dart';

class LocalLibraryRepositoryImpl implements LibraryRepository {
  final AppDatabase _db;
  final KeyStore _keyStore;
  final StreamController<void> _changes = StreamController<void>.broadcast();

  LocalLibraryRepositoryImpl({
    required AppDatabase database,
    KeyStore? keyStore,
  })  : _db = database,
        _keyStore = keyStore ?? KeyStore.instance;

  void _notify() {
    if (!_changes.isClosed) {
      _changes.add(null);
    }
  }

  void dispose() {
    _changes.close();
  }

  @override
  Future<Library> ensurePersonalLibrary({String ownerUserId = 'local_user'}) async {
    final existing = await getLibrary(LibraryRepository.personalLibraryId);
    if (existing != null) return existing;

    await CryptoCore.instance.init();
    final vaultKey = await _keyStore.getVaultKey();
    final now = DateTime.now().toUtc();
    final nameEnc = CryptoCore.instance.encryptText('Personal Diary', vaultKey);

    await _db.customStatement(
      '''
      INSERT OR IGNORE INTO libraries (id, name_enc, name_plain, owner_user_id, is_personal, key_epoch, created_at)
      VALUES (?, ?, NULL, ?, 1, 1, ?);
      ''',
      [
        LibraryRepository.personalLibraryId,
        nameEnc,
        ownerUserId,
        now.millisecondsSinceEpoch,
      ],
    );
    await _db.customStatement(
      '''
      INSERT OR IGNORE INTO library_members (library_id, user_id, role, status, joined_at)
      VALUES (?, ?, 'OWNER', 'ACTIVE', ?);
      ''',
      [
        LibraryRepository.personalLibraryId,
        ownerUserId,
        now.millisecondsSinceEpoch,
      ],
    );
    _notify();
    return (await getLibrary(LibraryRepository.personalLibraryId))!;
  }

  @override
  Stream<List<Library>> watchLibraries({bool includeDeleted = false}) {
    late StreamController<List<Library>> controller;
    StreamSubscription<void>? sub;

    Future<void> emit() async {
      try {
        final rows = await _fetchLibraries(includeDeleted: includeDeleted);
        if (!controller.isClosed) controller.add(rows);
      } catch (e, st) {
        if (!controller.isClosed) controller.addError(e, st);
      }
    }

    controller = StreamController<List<Library>>(
      onListen: () {
        emit();
        sub = _changes.stream.listen((_) => emit());
      },
      onCancel: () async {
        await sub?.cancel();
      },
    );
    return controller.stream;
  }

  Future<List<Library>> _fetchLibraries({bool includeDeleted = false}) async {
    await CryptoCore.instance.init();
    final vaultKey = await _keyStore.getVaultKey();
    final sql = includeDeleted
        ? 'SELECT * FROM libraries ORDER BY is_personal DESC, created_at DESC;'
        : 'SELECT * FROM libraries WHERE deleted_at IS NULL ORDER BY is_personal DESC, created_at DESC;';
    final rows = await _db.customSelect(sql).get();
    return rows.map((row) => _rowToLibrary(row, vaultKey)).toList();
  }

  @override
  Future<Library?> getLibrary(String libraryId) async {
    final rows = await _db.customSelect(
      'SELECT * FROM libraries WHERE id = ? LIMIT 1;',
      variables: [Variable.withString(libraryId)],
    ).get();
    if (rows.isEmpty) return null;
    await CryptoCore.instance.init();
    final vaultKey = await _keyStore.getVaultKey();
    return _rowToLibrary(rows.first, vaultKey);
  }

  @override
  Future<Library> createLibrary({
    required String name,
    required String ownerUserId,
    bool isPersonal = false,
  }) async {
    await CryptoCore.instance.init();
    final vaultKey = await _keyStore.getVaultKey();
    final suffix = Random().nextInt(0xFFFFFF).toRadixString(16).padLeft(6, '0');
    final id = 'lib_${DateTime.now().millisecondsSinceEpoch}_$suffix';
    final now = DateTime.now().toUtc();
    final nameEnc = CryptoCore.instance.encryptText(name.trim(), vaultKey);

    await _db.transaction(() async {
      await _db.customStatement(
        '''
        INSERT INTO libraries (id, name_enc, name_plain, owner_user_id, is_personal, key_epoch, created_at)
        VALUES (?, ?, NULL, ?, ?, 1, ?);
        ''',
        [id, nameEnc, ownerUserId, isPersonal ? 1 : 0, now.millisecondsSinceEpoch],
      );
      await _db.customStatement(
        '''
        INSERT INTO library_members (library_id, user_id, role, status, joined_at)
        VALUES (?, ?, 'OWNER', 'ACTIVE', ?);
        ''',
        [id, ownerUserId, now.millisecondsSinceEpoch],
      );
    });
    _notify();
    return Library(
      id: id,
      name: name.trim(),
      ownerUserId: ownerUserId,
      isPersonal: isPersonal,
      keyEpoch: 1,
      createdAt: now,
    );
  }

  @override
  Future<void> renameLibrary(String libraryId, String newName) async {
    await CryptoCore.instance.init();
    final vaultKey = await _keyStore.getVaultKey();
    final nameEnc = CryptoCore.instance.encryptText(newName.trim(), vaultKey);
    await _db.customStatement(
      'UPDATE libraries SET name_enc = ?, name_plain = NULL WHERE id = ?;',
      [nameEnc, libraryId],
    );
    _notify();
  }

  @override
  Future<void> tombstoneLibrary(String libraryId) async {
    await _db.customStatement(
      'UPDATE libraries SET deleted_at = ? WHERE id = ?;',
      [DateTime.now().toUtc().millisecondsSinceEpoch, libraryId],
    );
    _notify();
  }

  @override
  Future<List<LibraryMember>> getMembers(String libraryId) async {
    final rows = await _db.customSelect(
      'SELECT * FROM library_members WHERE library_id = ? ORDER BY joined_at ASC;',
      variables: [Variable.withString(libraryId)],
    ).get();
    return rows.map((row) {
      final removedMs = row.readNullable<int>('removed_at');
      return LibraryMember(
        libraryId: row.read<String>('library_id'),
        userId: row.read<String>('user_id'),
        role: LibraryRole.fromWire(row.read<String>('role')),
        status: MembershipStatus.fromWire(row.read<String>('status')),
        joinedAt: DateTime.fromMillisecondsSinceEpoch(row.read<int>('joined_at'), isUtc: true),
        removedAt: removedMs != null
            ? DateTime.fromMillisecondsSinceEpoch(removedMs, isUtc: true)
            : null,
      );
    }).toList();
  }

  @override
  Future<void> upsertMember(LibraryMember member) async {
    await _db.customStatement(
      '''
      INSERT INTO library_members (library_id, user_id, role, status, joined_at, removed_at)
      VALUES (?, ?, ?, ?, ?, ?)
      ON CONFLICT(library_id, user_id) DO UPDATE SET
        role = excluded.role,
        status = excluded.status,
        removed_at = excluded.removed_at;
      ''',
      [
        member.libraryId,
        member.userId,
        member.role.wireValue,
        member.status.wireValue,
        member.joinedAt.toUtc().millisecondsSinceEpoch,
        member.removedAt?.toUtc().millisecondsSinceEpoch,
      ],
    );
    _notify();
  }

  @override
  Future<void> removeMember(String libraryId, String userId) async {
    await _db.customStatement(
      '''
      UPDATE library_members
      SET status = 'REMOVED', removed_at = ?
      WHERE library_id = ? AND user_id = ?;
      ''',
      [DateTime.now().toUtc().millisecondsSinceEpoch, libraryId, userId],
    );
    _notify();
  }

  Library _rowToLibrary(QueryRow row, Uint8List vaultKey) {
    final nameEnc = row.readNullable<Uint8List>('name_enc');
    final namePlain = row.readNullable<String>('name_plain');
    String name = namePlain ?? 'Untitled Library';
    if (nameEnc != null) {
      try {
        name = CryptoCore.instance.decryptText(nameEnc, vaultKey);
      } catch (_) {
        name = 'Encrypted Library';
      }
    }
    final deletedMs = row.readNullable<int>('deleted_at');
    return Library(
      id: row.read<String>('id'),
      name: name,
      ownerUserId: row.read<String>('owner_user_id'),
      isPersonal: row.read<int>('is_personal') == 1,
      keyEpoch: row.read<int>('key_epoch'),
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.read<int>('created_at'), isUtc: true),
      deletedAt: deletedMs != null
          ? DateTime.fromMillisecondsSinceEpoch(deletedMs, isUtc: true)
          : null,
    );
  }
}
