import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// ignore: depend_on_referenced_packages
import 'package:path_provider_windows/path_provider_windows.dart';
import 'package:flutter_mobile/core/providers.dart';
import 'package:flutter_mobile/core/services/local_settings_service.dart';
import 'package:flutter_mobile/core/theme/index.dart';
import 'package:flutter_mobile/shared/widgets/create_album_dialog.dart';
import '../helpers/fake_entry_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  PathProviderWindows.registerWith();

  setUp(() {
    LocalSettingsService.instance.setMockInitialValues({});
  });

  Widget buildTestWidget(Widget child, FakeEntryRepository repo) {
    return ProviderScope(
      overrides: [
        entryRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(
        theme: AppTheme.coffeeLight(),
        home: Scaffold(body: child),
      ),
    );
  }

  group('CreateAlbumDialog', () {
    testWidgets('shows validation error when submitting empty name', (tester) async {
      final repo = FakeEntryRepository();
      await tester.pumpWidget(
        buildTestWidget(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => CreateAlbumDialog.show(context),
              child: const Text('Open Dialog'),
            ),
          ),
          repo,
        ),
      );

      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      expect(find.text('Name your album'), findsOneWidget);

      // Tap Create without entering text
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(find.text('Please enter an album name'), findsOneWidget);
      expect(repo.albums.isEmpty, isTrue);
    });

    testWidgets('creates album and closes dialog on valid input', (tester) async {
      final repo = FakeEntryRepository();
      await tester.pumpWidget(
        buildTestWidget(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => CreateAlbumDialog.show(context),
              child: const Text('Open Dialog'),
            ),
          ),
          repo,
        ),
      );

      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Kyoto Trip 2026');
      await tester.tap(find.text('Create'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      expect(repo.albums.length, 1);
      expect(repo.albums.first.name, 'Kyoto Trip 2026');
      expect(find.byType(CreateAlbumDialog), findsNothing);
    });
  });
}
