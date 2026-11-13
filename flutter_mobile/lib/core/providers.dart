/// App-level Riverpod providers for albums, memories, and flashbacks.
library;

import 'dart:io';
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_mobile/core/models/memory.dart';
import 'package:flutter_mobile/features/feed/domain/i_memory_repository.dart';
import 'package:flutter_mobile/features/feed/domain/use_cases/get_memories_use_case.dart';
import 'package:flutter_mobile/features/upload/domain/i_upload_repository.dart';

import 'package:flutter_mobile/core/crypto/key_store.dart';
import 'package:flutter_mobile/core/storage/storage_provider.dart';
import 'package:flutter_mobile/core/storage/local_storage_provider.dart';
import 'package:flutter_mobile/core/storage/local_storage_service.dart';
import 'package:flutter_mobile/core/utils/lru_cache.dart';
import 'package:flutter_mobile/features/feed/data/encrypted_memory_repository.dart';
import 'package:flutter_mobile/features/auth/presentation/widgets/username_dialog.dart';

import 'package:flutter_mobile/core/database/database.dart' hide Albums, Entries;
import 'package:flutter_mobile/core/models/diary_entry.dart';
import 'package:flutter_mobile/core/repositories/entry_repository.dart';
import 'package:flutter_mobile/core/repositories/entry_repository_impl.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final entryRepositoryProvider = Provider<EntryRepository>((ref) {
  final db = ref.watch(databaseProvider);
  final keyStore = ref.watch(keyStoreProvider);
  return EntryRepositoryImpl(database: db, keyStore: keyStore);
});

final diaryEntriesProvider = StreamProvider.family<List<DiaryEntry>, String?>((ref, albumId) {
  return ref.watch(entryRepositoryProvider).watchEntries(albumId: albumId);
});

final needsDetailsCountProvider = StreamProvider.family<int, String?>((ref, albumId) {
  return ref.watch(entryRepositoryProvider).watchNeedsDetailsCount(albumId: albumId);
});

final keyStoreProvider = Provider<KeyStore>((ref) => KeyStore.instance);

final localStorageProvider =
    Provider<LocalStorageProvider>((ref) => const LocalStorageProvider());

final storageProviderProvider = Provider<StorageProvider>((ref) {
  return ref.watch(localStorageProvider);
});

final memoryMediaCacheProvider = Provider<ByteBudgetLruCache>((ref) {
  return ByteBudgetLruCache(maxBytes: 50 * 1024 * 1024);
});

final memoryThumbCacheProvider = Provider<ByteBudgetLruCache>((ref) {
  return ByteBudgetLruCache(maxBytes: 20 * 1024 * 1024);
});

final memoryMetadataCacheProvider = Provider<Map<String, KiokuMemory>>((ref) {
  return <String, KiokuMemory>{};
});

final encryptedMemoryRepositoryProvider =
    Provider<EncryptedMemoryRepository>((ref) {
  final keyStore = ref.watch(keyStoreProvider);
  return EncryptedMemoryRepository(
    provider: () => ref.watch(storageProviderProvider),
    keyStore: keyStore,
    mediaCache: ref.watch(memoryMediaCacheProvider),
    thumbCache: ref.watch(memoryThumbCacheProvider),
    metadataCache: ref.watch(memoryMetadataCacheProvider),
  );
});

final memoryRepositoryProvider =
    Provider<IMemoryRepository>((ref) => ref.watch(encryptedMemoryRepositoryProvider));

final uploadRepositoryProvider =
    Provider<IUploadRepository>((ref) => ref.watch(encryptedMemoryRepositoryProvider));

/// Local username provider for greeting
class UsernameNotifier extends StateNotifier<String> {
  UsernameNotifier() : super('Storyteller') {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(UsernameDialog.prefKey);
    if (mounted && name != null && name.trim().isNotEmpty) {
      state = name.trim();
    }
  }

  Future<void> setUsername(String name) async {
    final trimmed = name.trim();
    state = trimmed.isEmpty ? 'Storyteller' : trimmed;
    final prefs = await SharedPreferences.getInstance();
    if (trimmed.isEmpty) {
      await prefs.remove(UsernameDialog.prefKey);
    } else {
      await prefs.setString(UsernameDialog.prefKey, trimmed);
    }
  }
}

final usernameProvider = StateNotifierProvider<UsernameNotifier, String>((ref) {
  return UsernameNotifier();
});

final getMemoriesUseCaseProvider = Provider<GetMemoriesUseCase>(
  (ref) => GetMemoriesUseCase(ref.watch(memoryRepositoryProvider)),
);

/// Id of the album currently shown in the feed / upload target.
class ActiveAlbum extends StateNotifier<String?> {
  ActiveAlbum() : super(null) {
    _load();
  }

  static const _key = 'active_album_id';

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted && state == null) {
        state = prefs.getString(_key);
      }
    } catch (_) {}
  }

  Future<void> set(String? id) async {
    state = id;
    final prefs = await SharedPreferences.getInstance();
    if (id == null) {
      await prefs.remove(_key);
    } else {
      await prefs.setString(_key, id);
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
    final albums = await ref.watch(memoryRepositoryProvider).getAlbums();
    final prefs = await SharedPreferences.getInstance();
    return albums.map((a) {
      final thumb = prefs.getString('album_thumb_${a.id}') ?? a.thumbnailPath;
      return a.copyWith(thumbnailPath: thumb, storageType: 'local');
    }).toList();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final albums = await ref.read(memoryRepositoryProvider).getAlbums();
      final prefs = await SharedPreferences.getInstance();
      return albums.map((a) {
        final thumb = prefs.getString('album_thumb_${a.id}') ?? a.thumbnailPath;
        return a.copyWith(thumbnailPath: thumb, storageType: 'local');
      }).toList();
    });
  }

  Future<Album> addAlbum(String name) async {
    try {
      final album = await ref.read(memoryRepositoryProvider).createAlbum(name);
      final enriched = album.copyWith(storageType: 'local');
      final currentList = state.valueOrNull ?? [];
      state = AsyncData([...currentList, enriched]);
      await ref.read(activeAlbumProvider.notifier).set(album.id);
      await refresh();
      return enriched;
    } on Exception catch (e) {
      throw AlbumException('Could not create album: $e');
    }
  }

  Future<void> setAlbumThumbnail(String albumId, String? thumbnailPath) async {
    final prefs = await SharedPreferences.getInstance();
    String? persistentPath = thumbnailPath;

    try {
      final base = await LocalStorageService.instance.baseDirectory;
      final thumbsDir = Directory('${base.parent.path}/Thumbnails');
      if (!await thumbsDir.exists()) {
        await thumbsDir.create(recursive: true);
      }

      if (await thumbsDir.exists()) {
        final oldMatches = thumbsDir
            .listSync()
            .whereType<File>()
            .where((f) => f.uri.pathSegments.last.startsWith('album_thumb_$albumId'));
        for (final oldFile in oldMatches) {
          try {
            await FileImage(oldFile).evict();
            await oldFile.delete();
          } catch (_) {}
        }
      }

      if (thumbnailPath != null && thumbnailPath.isNotEmpty) {
        final sourceFile = File(thumbnailPath);
        if (await sourceFile.exists()) {
          final ext = thumbnailPath.contains('.') ? thumbnailPath.split('.').last : 'jpg';
          final timestamp = DateTime.now().millisecondsSinceEpoch;
          final destFile = File('${thumbsDir.path}/album_thumb_${albumId}_$timestamp.$ext');
          await sourceFile.copy(destFile.path);
          persistentPath = destFile.path;
        }
      }
    } catch (_) {}

    if (persistentPath != null) {
      await prefs.setString('album_thumb_$albumId', persistentPath);
    } else {
      await prefs.remove('album_thumb_$albumId');
    }

    try {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    } catch (_) {}

    try {
      await LocalStorageService.instance.updateAlbumThumbnail(albumId, persistentPath);
    } catch (_) {}

    if (state.hasValue) {
      state = AsyncData(
        state.requireValue
            .map((a) => a.id == albumId ? a.copyWith(thumbnailPath: persistentPath) : a)
            .toList(),
      );
    }
  }
}

final albumsProvider = AsyncNotifierProvider<Albums, List<Album>>(
  Albums.new,
);

/// Provider for memories of a specific album
final albumMemoriesProvider = FutureProvider.family<List<KiokuMemory>, String>((ref, albumId) async {
  return await ref.watch(memoryRepositoryProvider).getMemories(albumId);
});

final isPaginatingMemoriesProvider = StateProvider<bool>((ref) => false);

/// Memories of the feed (shows all updates across all albums).
class Memories extends AsyncNotifier<List<KiokuMemory>> {
  String? _nextPageToken;
  bool _hasMore = true;
  bool _isLoadingMore = false;

  bool get hasMore => _hasMore;
  bool get isLoadingMore => _isLoadingMore;

  @override
  Future<List<KiokuMemory>> build() async {
    final albums = await ref.watch(albumsProvider.future);
    if (albums.isEmpty) {
      _nextPageToken = null;
      _hasMore = false;
      return const [];
    }

    final repo = ref.read(memoryRepositoryProvider);
    final results = await Future.wait(
      albums.map((album) async {
        try {
          final mems = await repo.getMemories(album.id);
          return mems.map((m) => m.copyWith(albumId: album.id, albumName: album.title)).toList();
        } catch (_) {
          return <KiokuMemory>[];
        }
      }),
    );
    final all = results.expand((m) => m).toList()
      ..sort((a, b) => b.addedAt.compareTo(a.addedAt));
    _nextPageToken = null;
    _hasMore = false;
    return all;
  }

  Future<void> refresh() async {
    final albums = await ref.read(albumsProvider.future);
    if (albums.isEmpty) {
      state = const AsyncData([]);
      return;
    }

    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(memoryRepositoryProvider);
      final results = await Future.wait(
        albums.map((album) async {
          try {
            final mems = await repo.getMemories(album.id);
            return mems.map((m) => m.copyWith(albumId: album.id, albumName: album.title)).toList();
          } catch (_) {
            return <KiokuMemory>[];
          }
        }),
      );
      final all = results.expand((m) => m).toList()
        ..sort((a, b) => b.addedAt.compareTo(a.addedAt));
      _nextPageToken = null;
      _hasMore = false;
      return all;
    });
  }

  Future<void> loadMore() async {
    if (!_hasMore || _isLoadingMore) return;
    final albumId = ref.read(activeAlbumProvider);
    if (albumId == null) return;
    _isLoadingMore = true;
    ref.read(isPaginatingMemoriesProvider.notifier).state = true;
    try {
      final page = await ref.read(memoryRepositoryProvider).getMemoriesPage(
        albumId,
        pageToken: _nextPageToken,
      );
      _nextPageToken = page.nextPageToken;
      _hasMore = page.nextPageToken != null;
      if (state.hasValue) {
        state = AsyncData([...state.requireValue, ...page.items]);
      }
    } finally {
      _isLoadingMore = false;
      ref.read(isPaginatingMemoriesProvider.notifier).state = false;
    }
  }

  Future<void> delete(String fileId) async {
    final albumId = ref.read(activeAlbumProvider);
    await ref.read(memoryRepositoryProvider).deleteMemory(fileId, albumId: albumId);
    if (albumId != null) {
      ref.invalidate(albumMemoriesProvider(albumId));
    }
    if (state.hasValue) {
      state = AsyncData(
        state.requireValue.where((m) => m.id != fileId).toList(),
      );
    }
  }
}

final memoriesProvider = AsyncNotifierProvider<Memories, List<KiokuMemory>>(
  Memories.new,
);

/// Filtered memories based on activeAlbumProvider (if set to a specific album).
final filteredMemoriesProvider = Provider<List<KiokuMemory>>((ref) {
  final all = ref.watch(memoriesProvider).value ?? const [];
  final activeAlbumId = ref.watch(activeAlbumProvider);
  if (activeAlbumId == null || activeAlbumId.isEmpty || activeAlbumId == 'all') {
    return all;
  }
  return all.where((m) => m.albumId == activeAlbumId).toList();
});

/// Derived provider: groups memories by day, memoized by Riverpod.
final groupedMemoriesProvider =
    Provider<List<({DateTime day, List<KiokuMemory> items})>>((ref) {
  final memories = ref.watch(filteredMemoriesProvider);
  final map = <String, ({DateTime day, List<KiokuMemory> items})>{};
  for (final item in memories) {
    final d = item.takenAt;
    if (d == null) continue;
    final day = DateTime(d.year, d.month, d.day);
    final key = day.toIso8601String();
    final existing = map[key];
    if (existing == null) {
      map[key] = (day: day, items: [item]);
    } else {
      map[key] = (day: day, items: [...existing.items, item]);
    }
  }
  return map.values.toList()..sort((a, b) => b.day.compareTo(a.day));
});

/// One flashback set, computed locally from memories across albums.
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
  final List<KiokuMemory> items;
}

/// Today's flashbacks: yearly, monthly, weekly.
final flashbacksProvider = FutureProvider<List<FlashbackSetData>>((ref) async {
  final albums = await ref.watch(albumsProvider.future);
  final repo = ref.read(memoryRepositoryProvider);
  final results = await Future.wait(
    albums.map((album) async {
      try {
        return await repo.getMemories(album.id);
      } catch (_) {
        return <KiokuMemory>[];
      }
    }),
  );
  final memories = results.expand((m) => m).toList();
  return _computeFlashbacks(memories);
});

List<FlashbackSetData> _computeFlashbacks(List<KiokuMemory> all) {
  final now = DateTime.now();
  final nowMonthDay = (now.month, now.day);

  final yearlyCandidates = all
      .where((m) {
        final t = m.takenAt;
        if (t == null) return false;
        return t.month == now.month &&
            t.day == now.day &&
            t.year < now.year;
      })
      .toList()
    ..sort((a, b) => (b.takenAt ?? DateTime(0)).compareTo(a.takenAt ?? DateTime(0)));

  final finalYearly = yearlyCandidates.isNotEmpty
      ? yearlyCandidates
      : all
            .where((m) {
              final t = m.takenAt;
              if (t == null) return false;
              return (t.month, t.day) == nowMonthDay && t.year < now.year;
            })
            .toList();
  _sortDesc(finalYearly);

  final prevMonth = now.month == 1 ? 12 : now.month - 1;
  final prevYear = now.month == 1 ? now.year - 1 : now.year;
  final finalMonthly = all
      .where((m) {
        final t = m.takenAt;
        if (t == null) return false;
        return t.month == prevMonth && t.year == prevYear;
      })
      .toList();
  _sortDesc(finalMonthly);

  final finalWeekly = all
      .where((m) {
        final t = m.takenAt;
        if (t == null) return false;
        return now.difference(t).inDays <= 7;
      })
      .toList();
  _sortDesc(finalWeekly);

  return [
    FlashbackSetData(
      period: 'yearly',
      periodTitle: '1 Year Ago Today',
      subtitle: "From last year's diary",
      items: finalYearly,
    ),
    FlashbackSetData(
      period: 'monthly',
      periodTitle: "Last Month's Album",
      subtitle: 'From last month',
      items: finalMonthly,
    ),
    FlashbackSetData(
      period: 'weekly',
      periodTitle: 'A Passing Memory',
      subtitle: 'From this week',
      items: finalWeekly,
    ),
  ];
}

void _sortDesc(List<KiokuMemory> list) =>
    list.sort((a, b) => (b.takenAt ?? DateTime(0)).compareTo(a.takenAt ?? DateTime(0)));
