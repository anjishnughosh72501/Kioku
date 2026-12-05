import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_mobile/core/models/album.dart';
import 'package:flutter_mobile/core/providers.dart';
import 'package:flutter_mobile/core/services/local_settings_service.dart';
import '../helpers/fake_entry_repository.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    LocalSettingsService.instance.setMockInitialValues({});
  });

  group('Albums notifier', () {
    test('addAlbum throws AlbumException on repository failure', () async {
      final fakeRepo = FakeEntryRepository(failCreation: true);
      final container = ProviderContainer(
        overrides: [
          entryRepositoryProvider.overrideWithValue(fakeRepo),
        ],
      );
      addTearDown(container.dispose);

      expect(
        () => container.read(albumsProvider.notifier).addAlbum('Failing Album'),
        throwsA(isA<AlbumException>()),
      );
    });

    test('addAlbum creates album and updates activeAlbumProvider and albums list', () async {
      final fakeRepo = FakeEntryRepository();
      final container = ProviderContainer(
        overrides: [
          entryRepositoryProvider.overrideWithValue(fakeRepo),
        ],
      );
      addTearDown(container.dispose);

      final album = await container.read(albumsProvider.notifier).addAlbum('Tokyo 2026');
      expect(album.name, 'Tokyo 2026');
      expect(container.read(activeAlbumProvider), 'album_1');
      final currentAlbums = container.read(albumsProvider).value;
      expect(currentAlbums?.any((a) => a.id == 'album_1' && a.name == 'Tokyo 2026'), isTrue);
    });

    test('setAlbumThumbnail updates album thumbnail and persists in state', () async {
      final fakeRepo = FakeEntryRepository(
        albums: [
          Album(id: '1', name: 'Summer', createdAt: DateTime.now()),
        ],
      );
      final container = ProviderContainer(
        overrides: [
          entryRepositoryProvider.overrideWithValue(fakeRepo),
        ],
      );
      addTearDown(container.dispose);

      // Load albums first
      await container.read(albumsProvider.future);

      // Update thumbnail
      await container.read(albumsProvider.notifier).setAlbumThumbnail('1', 'some/test/path.jpg');
      final updated = container.read(albumsProvider).value;
      final album1 = updated?.firstWhere((a) => a.id == '1');
      expect(album1?.thumbnailPath, 'some/test/path.jpg');
    });
  });
}
