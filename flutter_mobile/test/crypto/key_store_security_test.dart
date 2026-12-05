import 'package:flutter_test/flutter_test.dart';
import '../helpers/sodium_test_helper.dart';
import 'package:flutter_mobile/core/crypto/crypto_core.dart';
import 'package:flutter_mobile/core/crypto/key_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestSodiumPlatform.registerWith();

  setUpAll(() async {
    await CryptoCore.instance.init();
  });

  group('KeyStore Security Invariants', () {
    test('Initialize stores wrapped v2 vault key in secure storage and never raw vault key', () async {
      final storage = InMemorySecureStorage();
      final keyStore = KeyStore(storage: storage);

      await keyStore.initialize();
      final vaultKey = await keyStore.getVaultKey();
      expect(vaultKey.length, equals(32));

      // Verify v2 wrapped key hierarchy exists ONLY in secure storage
      expect(await storage.containsKey(key: 'kioku_sec_device_key'), isTrue);
      expect(await storage.containsKey(key: 'kioku_sec_device_wrapped_vault_key'), isTrue);
      expect(await storage.containsKey(key: 'kioku_sec_recovery_blob'), isTrue);
      expect(await storage.containsKey(key: 'kioku_sec_master_key'), isFalse);
    });
  });
}
