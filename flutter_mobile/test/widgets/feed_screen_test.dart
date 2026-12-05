import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_windows/path_provider_windows.dart';

import 'package:flutter_mobile/core/models/album.dart';
import 'package:flutter_mobile/core/models/diary_entry.dart';
import 'package:flutter_mobile/core/providers.dart';
import 'package:flutter_mobile/core/services/local_settings_service.dart';
import 'package:flutter_mobile/core/theme/index.dart';
import 'package:flutter_mobile/features/feed/presentation/screens/feed_screen.dart';
import '../helpers/fake_entry_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  PathProviderWindows.registerWith();

  setUp(() {
    LocalSettingsService.instance.setMockInitialValues({
      'active_album_id': 'album_1',
      'kioku_username': 'Alice',
      'kioku_username_prompted': true,
    });
  });

  group('FeedScreen', () {
    testWidgets('renders empty state when album has no entries', (tester) async {
      final repo = FakeEntryRepository(
        albums: [Album(id: 'album_1', name: 'Summer', createdAt: DateTime.now())],
        entries: [],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            entryRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.coffeeLight(),
            home: const FeedScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('This album is empty'), findsOneWidget);
      expect(find.text('Add Entry'), findsOneWidget);
    });

    testWidgets('renders empty state when no albums exist', (tester) async {
      final repo = FakeEntryRepository(
        albums: [],
        entries: [],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            entryRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.coffeeLight(),
            home: const FeedScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Start your private diary'), findsOneWidget);
      expect(find.text('Create Album'), findsOneWidget);
    });

    testWidgets('renders memory cards when entries exist', (tester) async {
      final repo = FakeEntryRepository(
        albums: [Album(id: 'album_1', name: 'Summer', createdAt: DateTime.now())],
        entries: [
          DiaryEntry(
            id: 'mem_1',
            albumId: 'album_1',
            kind: 'image',
            mime: 'image/jpeg',
            fileName: 'pic.jpg',
            sizeBytes: 100,
            mediaPath: 'vault/media/test.enc',
            caption: 'Morning matcha latte',
            addedAt: DateTime(2026, 6, 15),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            entryRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.coffeeLight(),
            home: const FeedScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Morning matcha latte'), findsOneWidget);
    });
  });
}
