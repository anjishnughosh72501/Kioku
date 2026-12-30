/// App-level Riverpod providers for Kioku Local Diary.
library;

import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_mobile/core/crypto/key_store.dart';
import 'package:flutter_mobile/core/database/database.dart' hide Albums, Entries;
import 'package:flutter_mobile/core/models/album.dart';
import 'package:flutter_mobile/core/models/diary_entry.dart';
import 'package:flutter_mobile/core/models/entry_cursor.dart';
import 'package:flutter_mobile/core/repositories/entry_repository.dart';
import 'package:flutter_mobile/core/repositories/entry_repository_impl.dart';
import 'package:flutter_mobile/core/networking/kioku_api_client.dart';
import 'package:flutter_mobile/core/services/backup_service.dart';
import 'package:flutter_mobile/core/services/local_settings_service.dart';
import 'package:flutter_mobile/features/auth/presentation/widgets/username_dialog.dart';
import 'package:flutter_mobile/features/downloads/domain/models/download_models.dart';
import 'package:flutter_mobile/features/friends/data/friends_api_client.dart';
import 'package:flutter_mobile/features/friends/domain/models/friend_models.dart';
import 'package:flutter_mobile/features/friends/domain/repositories/friends_repository.dart';
import 'package:flutter_mobile/features/libraries/data/local_library_repository_impl.dart';
import 'package:flutter_mobile/features/libraries/domain/models/library_models.dart';
import 'package:flutter_mobile/features/libraries/domain/repositories/library_repository.dart';
import 'package:flutter_mobile/features/media/data/local_media_repository_impl.dart';
import 'package:flutter_mobile/features/settings/domain/services/entitlement_service.dart';
import 'package:flutter_mobile/features/synchronization/data/local_sync_repository_impl.dart';
import 'package:flutter_mobile/features/synchronization/domain/repositories/sync_repository.dart';
import 'package:flutter_mobile/features/transfers/data/local_transfer_repository_impl.dart';
import 'package:flutter_mobile/features/transfers/domain/models/transfer_models.dart';
import 'package:flutter_mobile/features/transfers/domain/repositories/transfer_repository.dart';
import 'package:flutter_mobile/features/media/domain/models/media_item.dart';
import 'package:flutter_mobile/features/media/domain/repositories/local_media_repository.dart';
import 'package:flutter_mobile/features/variants/data/variant_generation_service_impl.dart';
import 'package:flutter_mobile/features/variants/domain/services/variant_generation_service.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  LocalSettingsService.instance.attachDatabase(db);
  ref.onDispose(db.close);
  return db;
});

final keyStoreProvider = Provider<KeyStore>((ref) => KeyStore.instance);

final entryRepositoryProvider = Provider<EntryRepository>((ref) {
  final db = ref.watch(databaseProvider);
  final keyStore = ref.watch(keyStoreProvider);
  return EntryRepositoryImpl(database: db, keyStore: keyStore);
});

final backupServiceProvider = Provider<BackupService>((ref) {
  final db = ref.watch(databaseProvider);
  final keyStore = ref.watch(keyStoreProvider);
  return BackupService(database: db, keyStore: keyStore);
});

final diaryEntriesProvider = StreamProvider.family<List<DiaryEntry>, String?>((ref, albumId) {
  return ref.watch(entryRepositoryProvider).watchEntries(albumId: albumId);
});

class PaginatedEntriesState {
  final List<DiaryEntry> extraEntries;
  final bool hasMore;
  final bool isLoadingMore;

  const PaginatedEntriesState({
    this.extraEntries = const [],
    this.hasMore = true,
    this.isLoadingMore = false,
  });

  PaginatedEntriesState copyWith({
    List<DiaryEntry>? extraEntries,
    bool? hasMore,
    bool? isLoadingMore,
  }) {
    return PaginatedEntriesState(
      extraEntries: extraEntries ?? this.extraEntries,
      hasMore: hasMore ?? this.hasMore,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    );
  }
}

class PaginatedEntriesNotifier extends StateNotifier<PaginatedEntriesState> {
  static const int pageSize = 40;

  PaginatedEntriesNotifier(this._ref, this._albumId)
      : super(const PaginatedEntriesState());

  final Ref _ref;
  final String? _albumId;

  Future<void> loadMore() async {
    if (state.isLoadingMore || !state.hasMore) return;
    final firstPage =
        _ref.read(diaryEntriesProvider(_albumId)).valueOrNull ?? const [];
    if (firstPage.length < pageSize && state.extraEntries.isEmpty) {
      state = state.copyWith(hasMore: false);
      return;
    }
    final currentAll = _merge(firstPage, state.extraEntries);
    if (currentAll.isEmpty) {
      state = state.copyWith(hasMore: false);
      return;
    }

    state = state.copyWith(isLoadingMore: true);
    try {
      final cursor = EntryCursor.fromEntry(currentAll.last);
      final repo = _ref.read(entryRepositoryProvider);
      final nextPage = await repo
          .watchEntries(albumId: _albumId, limit: pageSize, after: cursor)
          .first;
      if (!mounted) return;
      final existingIds = currentAll.map((e) => e.id).toSet();
      final fresh = nextPage.where((e) => !existingIds.contains(e.id)).toList();
      state = state.copyWith(
        extraEntries: [...state.extraEntries, ...fresh],
        hasMore: nextPage.length >= pageSize,
        isLoadingMore: false,
      );
    } catch (_) {
      if (!mounted) return;
      state = state.copyWith(isLoadingMore: false);
    }
  }

  void reset() {
    state = const PaginatedEntriesState();
  }

  static List<DiaryEntry> _merge(
    List<DiaryEntry> firstPage,
    List<DiaryEntry> extra,
  ) {
    if (extra.isEmpty) return firstPage;
    final seen = <String>{for (final e in firstPage) e.id};
    return [
      ...firstPage,
      for (final e in extra)
        if (seen.add(e.id)) e,
    ];
  }
}

final paginatedEntriesPagerProvider = StateNotifierProvider.autoDispose
    .family<PaginatedEntriesNotifier, PaginatedEntriesState, String?>(
  (ref, albumId) => PaginatedEntriesNotifier(ref, albumId),
);

final paginatedEntriesProvider =
    Provider.autoDispose.family<AsyncValue<List<DiaryEntry>>, String?>(
  (ref, albumId) {
    final firstPageAsync = ref.watch(diaryEntriesProvider(albumId));
    final pager = ref.watch(paginatedEntriesPagerProvider(albumId));
    return firstPageAsync.whenData(
      (firstPage) => PaginatedEntriesNotifier._merge(
        firstPage,
        pager.extraEntries,
      ),
    );
  },
);

final needsDetailsCountProvider = StreamProvider.family<int, String?>((ref, albumId) {
  return ref.watch(entryRepositoryProvider).watchNeedsDetailsCount(albumId: albumId);
});

final needsDetailsEntriesProvider = StreamProvider.family<List<DiaryEntry>, String?>((ref, albumId) {
  return ref.watch(entryRepositoryProvider).watchNeedsDetailsEntries(albumId: albumId);
});

/// Local username provider for greeting
class UsernameNotifier extends StateNotifier<String> {
  UsernameNotifier() : super('Storyteller') {
    _load();
  }

  Future<void> _load() async {
    final name = await LocalSettingsService.instance.getString(UsernameDialog.prefKey);
    if (mounted && name != null && name.trim().isNotEmpty) {
      state = name.trim();
    }
  }

  Future<void> setUsername(String name) async {
    final trimmed = name.trim();
    state = trimmed.isEmpty ? 'Storyteller' : trimmed;
    if (trimmed.isEmpty) {
      await LocalSettingsService.instance.remove(UsernameDialog.prefKey);
    } else {
      await LocalSettingsService.instance.setString(UsernameDialog.prefKey, trimmed);
    }
  }
}

final usernameProvider = StateNotifierProvider<UsernameNotifier, String>((ref) {
  return UsernameNotifier();
});

/// Id of the album currently shown in the feed / upload target.
class ActiveAlbum extends StateNotifier<String?> {
  ActiveAlbum() : super(null) {
    _load();
  }

  static const _key = 'active_album_id';

  Future<void> _load() async {
    try {
      final id = await LocalSettingsService.instance.getString(_key);
      if (mounted && state == null) {
        state = id;
      }
    } catch (_) {}
  }

  Future<void> set(String? id) async {
    state = id;
    if (id == null) {
      await LocalSettingsService.instance.remove(_key);
    } else {
      await LocalSettingsService.instance.setString(_key, id);
    }
  }
}

final activeAlbumProvider =
    StateNotifierProvider<ActiveAlbum, String?>((ref) => ActiveAlbum());

class AlbumException implements Exception {
  final String message;
  const AlbumException(this.message);
  @override
  String toString() => message;
}

/// All local albums in the user's private diary.
class Albums extends AsyncNotifier<List<Album>> {
  @override
  Future<List<Album>> build() async {
    final repo = ref.watch(entryRepositoryProvider);
    final stream = repo.watchAlbums();
    final sub = stream.listen((albums) {
      state = AsyncData(albums);
    });
    ref.onDispose(sub.cancel);
    return await stream.first;
  }

  Future<void> refresh() async {
    final repo = ref.read(entryRepositoryProvider);
    state = AsyncData(await repo.watchAlbums().first);
  }

  Future<Album> addAlbum(String name) async {
    try {
      final repo = ref.read(entryRepositoryProvider);
      final album = await repo.createAlbum(name);
      await ref.read(activeAlbumProvider.notifier).set(album.id);
      await refresh();
      return album;
    } on Exception catch (e) {
      throw AlbumException('Could not create album: $e');
    }
  }

  Future<void> setAlbumThumbnail(String albumId, String? thumbnailPath) async {
    final repo = ref.read(entryRepositoryProvider);
    await repo.setCover(
      albumId,
      thumbnailPath != null && thumbnailPath.isNotEmpty ? File(thumbnailPath) : null,
    );
    ref.invalidate(albumCoverProvider(albumId));
    await refresh();
  }
}

final albumsProvider = AsyncNotifierProvider<Albums, List<Album>>(
  Albums.new,
);

final albumCoverProvider = FutureProvider.family<Uint8List?, String>((ref, albumId) async {
  return await ref.watch(entryRepositoryProvider).albumCoverBytes(albumId);
});

/// One flashback set, computed locally from diary entries across albums.
class FlashbackSetData {
  const FlashbackSetData({
    required this.period,
    required this.periodTitle,
    required this.subtitle,
    required this.items,
  });

  final String period;
  final String periodTitle;
  final String subtitle;
  final List<DiaryEntry> items;
}

/// Today's flashbacks: yearly, monthly, weekly.
final flashbacksProvider = FutureProvider<List<FlashbackSetData>>((ref) async {
  final repo = ref.watch(entryRepositoryProvider);
  final now = DateTime.now();

  final onThisDay = await repo.entriesOnThisDay(now);
  final prevMonth = now.month == 1 ? 12 : now.month - 1;
  final prevYear = now.month == 1 ? now.year - 1 : now.year;
  final inMonth = await repo.entriesInMonth(prevYear, prevMonth);
  final lastWeek = await repo.entriesInLastDays(now, 7);

  final sets = <FlashbackSetData>[];
  if (onThisDay.isNotEmpty) {
    sets.add(FlashbackSetData(
      period: 'yearly',
      periodTitle: 'On This Day',
      subtitle: '${now.day}/${now.month} in past years',
      items: onThisDay,
    ));
  }
  if (inMonth.isNotEmpty) {
    sets.add(FlashbackSetData(
      period: 'monthly',
      periodTitle: "Last Month's Memories",
      subtitle: '$prevMonth/$prevYear',
      items: inMonth,
    ));
  }
  if (lastWeek.isNotEmpty) {
    sets.add(FlashbackSetData(
      period: 'weekly',
      periodTitle: 'This Week',
      subtitle: 'Past 7 days',
      items: lastWeek,
    ));
  }
  return sets;
});

// ===== Phase 1: Local-First Library, Media Variant & Storage Providers =====

final libraryRepositoryProvider = Provider<LibraryRepository>((ref) {
  final db = ref.watch(databaseProvider);
  final keyStore = ref.watch(keyStoreProvider);
  final repo = LocalLibraryRepositoryImpl(database: db, keyStore: keyStore);
  ref.onDispose(repo.dispose);
  return repo;
});

final localMediaRepositoryProvider = Provider<LocalMediaRepository>((ref) {
  final db = ref.watch(databaseProvider);
  final keyStore = ref.watch(keyStoreProvider);
  final repo = LocalMediaRepositoryImpl(database: db, keyStore: keyStore);
  ref.onDispose(repo.dispose);
  return repo;
});

final librariesProvider = StreamProvider<List<Library>>((ref) {
  return ref.watch(libraryRepositoryProvider).watchLibraries();
});

final mediaItemsProvider = StreamProvider.family<List<MediaItem>, String>((ref, libraryId) {
  return ref.watch(localMediaRepositoryProvider).watchMediaItems(libraryId: libraryId);
});

final storageBreakdownProvider = FutureProvider.autoDispose<StorageBreakdown>((ref) {
  return ref.watch(localMediaRepositoryProvider).computeStorageBreakdown();
});

final downloadPreferencesProvider =
    FutureProvider.autoDispose.family<DownloadPreferences, String>((ref, scope) {
  return ref.watch(localMediaRepositoryProvider).getDownloadPreferences(scope: scope);
});

final variantGenerationServiceProvider = Provider<VariantGenerationService>((ref) {
  return VariantGenerationServiceImpl();
});

final kiokuApiClientProvider = Provider<KiokuApiClient>((ref) {
  final secureStorage = FlutterSecureStorageWrapper();
  return KiokuApiClient(
    readToken: () => secureStorage.read(key: 'kioku_session_token'),
  );
});

final friendsRepositoryProvider = Provider<FriendsRepository>((ref) {
  return FriendsApiClient(ref.watch(kiokuApiClientProvider));
});

final friendRelationshipsProvider =
    FutureProvider.autoDispose<List<FriendshipRecord>>((ref) {
  return ref.watch(friendsRepositoryProvider).listRelationships();
});

final syncRepositoryProvider = Provider<SyncRepository>((ref) {
  return LocalSyncRepositoryImpl(ref.watch(databaseProvider));
});

final transferRepositoryProvider = Provider<TransferRepository>((ref) {
  final repo = LocalTransferRepositoryImpl(ref.watch(databaseProvider));
  ref.onDispose(repo.dispose);
  return repo;
});

final transferJobsProvider = StreamProvider<List<TransferJob>>((ref) {
  return ref.watch(transferRepositoryProvider).watchTransferJobs();
});

final entitlementServiceProvider = Provider<EntitlementService>((ref) {
  return const MvpEntitlementService();
});
