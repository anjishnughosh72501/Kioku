// Kioku smoke test — verifies the app boots to onboarding or feed screen.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_mobile/main.dart';
import 'package:flutter_mobile/core/crypto/key_store.dart';
import 'package:flutter_mobile/core/services/local_settings_service.dart';
import 'package:flutter_mobile/features/feed/presentation/screens/feed_screen.dart';

void main() {
  setUp(() {
    KeyStore.instance = KeyStore(storage: InMemorySecureStorage());
    KeyStore.instance.hasExistingDataOverride = () => false;
  });

  tearDown(() {
    KeyStore.instance = KeyStore();
  });

  testWidgets('App boots without crashing and shows onboarding for new users', (WidgetTester tester) async {
    LocalSettingsService.instance.setMockInitialValues({});

    await tester.pumpWidget(const ProviderScope(child: KiokuApp()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Private On Your Device'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
  });

  testWidgets('App boots directly to Feed when onboarding is completed on first startup', (WidgetTester tester) async {
    LocalSettingsService.instance.setMockInitialValues({'kioku_onboarding_done': true});

    await tester.pumpWidget(const ProviderScope(child: KiokuApp()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(FeedScreen), findsOneWidget);
  });

  testWidgets('App boots directly to Feed on later startups without showing Join or Onboarding', (WidgetTester tester) async {
    LocalSettingsService.instance.setMockInitialValues({
      'kioku_onboarding_done': true,
      'first_startup_completed': true,
      'kioku_username_prompted': true,
    });

    await tester.pumpWidget(const ProviderScope(child: KiokuApp()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(FeedScreen), findsOneWidget);
    expect(find.text('Sign in with Google'), findsNothing);
    expect(find.text('Welcome to Kioku'), findsNothing);
  });
}
