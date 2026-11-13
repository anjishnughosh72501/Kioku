import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium_libs/src/platforms/sodium_windows.dart';
import 'package:flutter_mobile/core/crypto/crypto_core.dart';
import 'package:flutter_mobile/core/crypto/key_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SodiumWindows.registerWith();

  setUpAll(() async {
    await CryptoCore.instance.init();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('KeyStore Security Invariants', () {
    test('Initialize NEVER writes key material to SharedPreferences', () async {
      final storage = InMemorySecureStorage();
      final keyStore = KeyStore(storage: storage);

      await keyStore.initialize();
      final vaultKey = await keyStore.getVaultKey();
      expect(vaultKey.length, equals(32));

      final prefs = await SharedPreferences.getInstance();
      final allKeys = prefs.getKeys();

      // Invariant: zero keys in SharedPreferences should contain any kioku_sec_* keys
      final leakedKeys = allKeys.where((k) => k.contains('kioku_sec_') || k.contains('backup')).toList();
      expect(leakedKeys, isEmpty);

      // Verify that the vault key exists ONLY in the secure storage provider
      expect(await storage.containsKey(key: 'kioku_sec_master_key'), isTrue);
    });
  });
}
