import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/sodium_test_helper.dart';
import 'package:flutter_mobile/core/crypto/crypto_core.dart';
import 'package:flutter_mobile/core/crypto/key_store.dart';
import 'package:flutter_mobile/core/crypto/recovery_service.dart';
import 'package:flutter_mobile/core/services/app_lock_service.dart';
import 'package:flutter_mobile/features/auth/presentation/screens/app_lock_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestSodiumPlatform.registerWith();

  setUpAll(() async {
    await CryptoCore.instance.init();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    AppLockService.instance.resetForTesting();
  });

  test('Cold start init() locks when PIN is already enabled', () async {
    await AppLockService.instance.init();
    await AppLockService.instance.setPin('12345');
    expect(AppLockService.instance.isLocked, isFalse);

    // Simulate cold start with persisted prefs & secure storage
    AppLockService.instance.resetForTesting();
    await AppLockService.instance.init();

    expect(AppLockService.instance.isEnabled, isTrue);
    expect(AppLockService.instance.isLocked, isTrue);
  });

  testWidgets('5-digit PIN can be entered on AppLockScreen to unlock', (tester) async {
    await AppLockService.instance.init();
    await AppLockService.instance.setPin('12345');
    AppLockService.instance.lock();

    await tester.pumpWidget(
      const MaterialApp(
        home: AppLockGate(
          child: Scaffold(body: Text('Secret Diary Content')),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(AppLockService.instance.isLocked, isTrue);

    for (final d in ['1', '2', '3', '4', '5']) {
      await tester.tap(find.text(d));
      await tester.pump();
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(AppLockService.instance.isLocked, isFalse);
  });

  testWidgets('6-digit PIN can be entered on AppLockScreen to unlock', (tester) async {
    await AppLockService.instance.init();
    await AppLockService.instance.setPin('654321');
    AppLockService.instance.lock();

    await tester.pumpWidget(
      const MaterialApp(
        home: AppLockGate(
          child: Scaffold(body: Text('Secret Diary Content')),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    for (final d in ['6', '5', '4', '3', '2', '1']) {
      await tester.tap(find.text(d));
      await tester.pump();
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(AppLockService.instance.isLocked, isFalse);
  });

  testWidgets(
    'Forgot PIN opens bottom sheet without Navigator crash and rejects wrong phrase',
    timeout: const Timeout(Duration(seconds: 10)),
    (tester) async {
    final storage = InMemorySecureStorage();
    final ks = KeyStore(storage: storage)..hasExistingDataOverride = () => false;
    await ks.initialize();
    KeyStore.instance = ks;

    await AppLockService.instance.init();
    await AppLockService.instance.setPin('1234');
    AppLockService.instance.lock();

    // Put AppLockGate above a MaterialApp-like child (simulating MaterialApp.router builder)
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => AppLockGate(child: child!),
        home: const Scaffold(body: Text('Secret Diary Content')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.textContaining('Forgot PIN?'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Recover with Recovery Phrase'), findsOneWidget);

    final wrongPhrase = RecoveryService.instance.generateRecoveryPhrase();
    await tester.enterText(find.byType(TextField).at(0), wrongPhrase);
    await tester.enterText(find.byType(TextField).at(1), '9999');
    await tester.pump();
    await tester.tap(find.text('Reset PIN & Unlock'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(AppLockService.instance.isLocked, isTrue);
    expect(find.textContaining('does not match'), findsOneWidget);
  });
}
