import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_mobile/core/models/album.dart';
import 'package:flutter_mobile/core/models/diary_entry.dart';
import 'package:flutter_mobile/core/providers.dart';
import 'package:flutter_mobile/core/services/local_settings_service.dart';
import 'package:flutter_mobile/core/theme/index.dart';
import 'package:flutter_mobile/features/albums/presentation/screens/album_detail_screen.dart';
import 'package:flutter_mobile/features/feed/presentation/screens/feed_screen.dart';
import '../helpers/fake_entry_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    LocalSettingsService.instance.setMockInitialValues({
      'active_album_id': 'album_1',
      'kioku_username': 'Alice',
      'kioku_username_prompted': true,
    });
  });

  List<DiaryEntry> makeEntries(int count) {
    final base = DateTime(2026, 6, 15, 12, 0);
    return List.generate(count, (i) {
      final dt = base.subtract(Duration(days: i));
      return DiaryEntry(
        id: 'entry_${i.toString().padLeft(3, '0')}',
        albumId: 'album_1',
        kind: 'image',
        mime: 'image/jpeg',
        fileName: 'pic_$i.jpg',
        sizeBytes: 100,
        mediaPath: 'vault/media/pic_$i.enc',
        caption: 'Memory #$i',
        addedAt: dt,
      );
    });
  }

  testWidgets('FeedScreen paginates past 40 entries using EntryCursor', (tester) async {
    final album = Album(id: 'album_1', name: 'Trip', createdAt: DateTime(2026, 1, 1));
    final repo = FakeEntryRepository(
      albums: [album],
      entries: makeEntries(45),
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

    // Initially only 40 entries loaded; Memory #44 is not yet loaded
    expect(find.text('Memory #0'), findsOneWidget);
    expect(find.text('Memory #44'), findsNothing);

    // Scroll down step-by-step to trigger pagination and bring Memory #44 into view
    await tester.scrollUntilVisible(
      find.text('Memory #44'),
      600,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 60,
    );
    await tester.pumpAndSettle();

    expect(find.text('Memory #44'), findsOneWidget);
  });

  testWidgets('AlbumDetailScreen paginates past 40 entries using EntryCursor', (tester) async {
    final album = Album(id: 'album_1', name: 'Trip', createdAt: DateTime(2026, 1, 1));
    final repo = FakeEntryRepository(
      albums: [album],
      entries: makeEntries(45),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          entryRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: AppTheme.coffeeLight(),
          home: AlbumDetailScreen(albumId: 'album_1', album: album),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('40 entries'), findsOneWidget);

    // Scroll down step-by-step to trigger pagination and bring entry_044 into view
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('entry_044')),
      500,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 40,
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('entry_044')), findsOneWidget);
  });
}
