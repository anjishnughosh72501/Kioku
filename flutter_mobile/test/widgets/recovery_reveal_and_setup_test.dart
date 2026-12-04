import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/sodium_test_helper.dart';
import 'package:flutter_mobile/core/crypto/crypto_core.dart';
import 'package:flutter_mobile/core/crypto/key_store.dart';
import 'package:flutter_mobile/core/services/app_lock_service.dart';
import 'package:flutter_mobile/core/theme/index.dart';
import 'package:flutter_mobile/features/auth/presentation/screens/recovery_phrase_reveal_screen.dart';
import 'package:flutter_mobile/features/auth/presentation/screens/recovery_setup_screen.dart';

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
    final ks = KeyStore(storage: InMemorySecureStorage())
      ..hasExistingDataOverride = () => false;
    await ks.initialize();
    KeyStore.instance = ks;
  });

  testWidgets('RecoveryPhraseRevealScreen requires PIN before showing 24 words when lock is enabled', (tester) async {
    await AppLockService.instance.init();
    await AppLockService.instance.setPin('4321');
    final phrase = await KeyStore.instance.getRecoveryPhrase();
    final firstWord = phrase.split(' ').first;

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.coffeeLight(),
          home: const RecoveryPhraseRevealScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Words must NOT be visible before authentication
    expect(find.text(firstWord), findsNothing);
    expect(find.textContaining('Enter PIN'), findsOneWidget);

    // Wrong PIN keeps words hidden
    await tester.enterText(find.byType(TextField), '0000');
    await tester.tap(find.text('Verify & Reveal'));
    await tester.pumpAndSettle();
    expect(find.text(firstWord), findsNothing);

    // Correct PIN reveals 24 words
    await tester.enterText(find.byType(TextField), '4321');
    await tester.tap(find.text('Verify & Reveal'));
    await tester.pumpAndSettle();
    expect(find.text(firstWord), findsOneWidget);
  });

  testWidgets('RecoverySetupScreen requires confirming prompted words before finishing', (tester) async {
    final phrase = await KeyStore.instance.getRecoveryPhrase();
    final words = phrase.split(' ');
    var completed = false;

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.coffeeLight(),
          home: RecoverySetupScreen(
            confirmIndices: const [2, 10, 18],
            onCompleted: () => completed = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Step 1: shows words and button to proceed to confirmation
    expect(find.text(words[0]), findsOneWidget);
    final confirmWordsBtn = find.text('I Saved My Phrase — Confirm Words');
    await tester.ensureVisible(confirmWordsBtn);
    await tester.tap(confirmWordsBtn);
    await tester.pumpAndSettle();

    // Wrong confirmation word fails
    await tester.enterText(find.byType(TextField).at(0), 'wrongword');
    await tester.enterText(find.byType(TextField).at(1), words[10]);
    await tester.enterText(find.byType(TextField).at(2), words[18]);
    final confirmContinueBtn = find.text('Confirm & Continue');
    await tester.ensureVisible(confirmContinueBtn);
    await tester.tap(confirmContinueBtn);
    await tester.pumpAndSettle();
    expect(completed, isFalse);

    // Correct confirmation words succeed
    await tester.enterText(find.byType(TextField).at(0), words[2]);
    await tester.enterText(find.byType(TextField).at(1), words[10]);
    await tester.enterText(find.byType(TextField).at(2), words[18]);
    await tester.ensureVisible(confirmContinueBtn);
    await tester.tap(confirmContinueBtn);
    await tester.pumpAndSettle();
    expect(completed, isTrue);
  });
}
