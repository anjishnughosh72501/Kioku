import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'crypto_core.dart';
import 'encrypted_envelope.dart';
import 'recovery_service.dart';

class VaultRecoveryRequiredException implements Exception {
  final String message;
  const VaultRecoveryRequiredException([
    this.message = 'An existing vault was detected, but encryption keys are missing from secure storage. '
        'Please restore your access using your 24-word recovery phrase.',
  ]);

  @override
  String toString() => message;
}

class VaultDecryptionException implements Exception {
  final String message;
  const VaultDecryptionException([
    this.message = 'The provided recovery phrase failed to decrypt the existing vault keys.',
  ]);

  @override
  String toString() => message;
}

abstract class ISecureStorageProvider {
  Future<String?> read({required String key});
  Future<void> write({required String key, required String? value});
  Future<void> delete({required String key});
  Future<bool> containsKey({required String key});
  Future<Map<String, String>> readAll();
}

class FlutterSecureStorageWrapper implements ISecureStorageProvider {
  final FlutterSecureStorage _storage;

  FlutterSecureStorageWrapper([FlutterSecureStorage? storage])
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
              iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
            );

  @override
  Future<String?> read({required String key}) => _storage.read(key: key);

  @override
  Future<void> write({required String key, required String? value}) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete({required String key}) => _storage.delete(key: key);

  @override
  Future<bool> containsKey({required String key}) =>
      _storage.containsKey(key: key);

  @override
  Future<Map<String, String>> readAll() => _storage.readAll();
}

@visibleForTesting
class InMemorySecureStorage implements ISecureStorageProvider {
  final Map<String, String> _data = {};

  @override
  Future<String?> read({required String key}) async => _data[key];

  @override
  Future<void> write({required String key, required String? value}) async {
    if (value == null) {
      _data.remove(key);
    } else {
      _data[key] = value;
    }
  }

  @override
  Future<void> delete({required String key}) async => _data.remove(key);

  @override
  Future<bool> containsKey({required String key}) async => _data.containsKey(key);

  @override
  Future<Map<String, String>> readAll() async => Map<String, String>.from(_data);

  void clear() => _data.clear();
}

class KeyStore {
  KeyStore({
    ISecureStorageProvider? storage,
    Future<Directory> Function()? kiokuDirProvider,
    this.verifyKeyAgainstVault,
  })  : _storage = storage ?? FlutterSecureStorageWrapper(),
        _kiokuDirProvider = kiokuDirProvider;

  static KeyStore instance = KeyStore();

  final ISecureStorageProvider _storage;
  final Future<Directory> Function()? _kiokuDirProvider;
  Future<bool> Function(Uint8List candidateKey)? verifyKeyAgainstVault;

  static const _kKeyHierarchyVersion = 'kioku_sec_key_version';
  static const _kDeviceKey = 'kioku_sec_device_key';
  static const _kDeviceWrappedVaultKey = 'kioku_sec_device_wrapped_vault_key';
  static const _kDeviceWrappedVaultNonce = 'kioku_sec_device_wrapped_vault_nonce';
  static const _kVaultKey = 'kioku_sec_master_key';
  static const _kLegacyMasterKey = 'kioku_sec_vault_key';
  static const _kRecoveryBlob = 'kioku_sec_recovery_blob';
  static const _kRecoveryNonce = 'kioku_sec_recovery_nonce';
  static const _kRecoveryPhraseEncrypted = 'kioku_sec_rec_phrase_enc';
  static const _kRecoveryPhraseNonce = 'kioku_sec_rec_phrase_nonce';
  static const _kCollectionKeyPrefix = 'kioku_sec_coll_key_';
  static const _kCollectionNoncePrefix = 'kioku_sec_coll_nonce_';

  Uint8List? _cachedVaultKey;

  bool _needsRecovery = false;
  bool get needsRecovery => _needsRecovery;

  /// Test hook to simulate existing encrypted data in environments without disk
  bool Function()? hasExistingDataOverride;

  /// Check whether vault key is absent AND existing encrypted vault data is detected.
  Future<bool> checkNeedsRecovery() async {
    if (await hasVaultKey()) {
      _needsRecovery = false;
      return false;
    }
    _needsRecovery = await hasExistingEncryptedData();
    return _needsRecovery;
  }

  /// Check if vault key exists (either v2 device-wrapped key or v1 raw key)
  Future<bool> hasVaultKey() async {
    if (_cachedVaultKey != null) return true;
    final hasV2 = await _storage.containsKey(key: _kDeviceKey) &&
        await _storage.containsKey(key: _kDeviceWrappedVaultKey) &&
        await _storage.containsKey(key: _kDeviceWrappedVaultNonce);
    if (hasV2) return true;
    if (await _storage.containsKey(key: _kVaultKey)) return true;
    return await _storage.containsKey(key: _kLegacyMasterKey);
  }

  Future<bool> hasMasterKey() => hasVaultKey();

  /// Check whether prior encrypted vault data exists on device
  Future<bool> hasExistingEncryptedData() async {
    if (hasExistingDataOverride != null) {
      return hasExistingDataOverride!();
    }

    // 1. Check secure storage for existing collection keys, legacy keys, or recovery blob
    try {
      final all = await _storage.readAll();
      for (final key in all.keys) {
        if (key.startsWith(_kCollectionKeyPrefix) ||
            key == _kRecoveryBlob ||
            key == _kRecoveryPhraseEncrypted) {
          return true;
        }
      }
    } catch (_) {}

    // 2. Check physical directory on disk
    try {
      final kiokuDir = await _getKiokuDir();
      final dir = Directory('${kiokuDir.path}/vault');
      if (dir.existsSync()) {
        final contents = dir.listSync(recursive: true);
        if (contents.whereType<File>().isNotEmpty) {
          return true;
        }
      }
      final oldDir = Directory('${kiokuDir.path}/Albums');
      if (oldDir.existsSync()) {
        final contents = oldDir.listSync();
        if (contents.isNotEmpty) {
          return true;
        }
      }
    } catch (_) {}

    return false;
  }

  Future<Directory> _getKiokuDir() async {
    if (_kiokuDirProvider != null) {
      return _kiokuDirProvider();
    }
    final appDocs = await getApplicationDocumentsDirectory();
    return Directory('${appDocs.path}/Kioku');
  }

  Future<bool> _verifyCandidateKeyOnDisk(Uint8List candidateKey) async {
    if (verifyKeyAgainstVault != null) {
      return await verifyKeyAgainstVault!(candidateKey);
    }
    try {
      final kiokuDir = await _getKiokuDir();
      final vaultDir = Directory('${kiokuDir.path}/vault');
      if (!vaultDir.existsSync()) return true;
      final encFiles = vaultDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.enc'))
          .toList();
      if (encFiles.isEmpty) return true;
      await EncryptedEnvelopeV2.decryptToMemory(
        sourceFile: encFiles.first,
        vaultKey: candidateKey,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Initialize keystore: generates vaultKey if not present.
  /// If encrypted data exists without vaultKey, requires recoveryPhrase.
  Future<String?> initialize({String? recoveryPhrase}) async {
    await CryptoCore.instance.init();
    if (await hasVaultKey()) {
      await getVaultKey();
      return null;
    }

    if (await hasExistingEncryptedData()) {
      _needsRecovery = true;
      if (recoveryPhrase != null && recoveryPhrase.trim().isNotEmpty) {
        await restoreFromRecoveryPhrase(recoveryPhrase);
        _needsRecovery = false;
        return null;
      }
      throw const VaultRecoveryRequiredException(
        'An existing vault was detected, but encryption keys are missing from secure storage. '
        'Please restore your access using your 24-word recovery phrase.',
      );
    }

    // Safe fresh initialization: random 256-bit vaultKey wrapped by deviceKey and recoveryKey
    final phrase = recoveryPhrase ?? RecoveryService.instance.generateRecoveryPhrase();
    final recoveryKey = RecoveryService.instance.phraseToKey(phrase);
    final vaultKey = CryptoCore.instance.generateRandomKey();
    await _storeWrappedVaultKeyV2(
      vaultKey: vaultKey,
      recoveryKey: recoveryKey,
      phrase: phrase,
    );

    _cachedVaultKey = vaultKey;
    _needsRecovery = false;
    return null;
  }

  /// Persists an already-generated [vaultKey] wrapped by a fresh deviceKey and
  /// [recoveryPhrase] (used when committing a backup restore on a new device).
  Future<void> storeFreshVaultKey({
    required Uint8List vaultKey,
    required String recoveryPhrase,
  }) async {
    await CryptoCore.instance.init();
    final recoveryKey = RecoveryService.instance.phraseToKey(recoveryPhrase);
    await _storeWrappedVaultKeyV2(
      vaultKey: vaultKey,
      recoveryKey: recoveryKey,
      phrase: recoveryPhrase,
    );
    _cachedVaultKey = vaultKey;
    _needsRecovery = false;
  }

  Future<void> _storeWrappedVaultKeyV2({
    required Uint8List vaultKey,
    required Uint8List recoveryKey,
    required String phrase,
  }) async {
    final deviceKey = CryptoCore.instance.generateRandomKey();
    final deviceWrapped = CryptoCore.instance.wrapKey(vaultKey, deviceKey);
    await _storage.write(key: _kDeviceKey, value: base64Encode(deviceKey));
    await _storage.write(
      key: _kDeviceWrappedVaultKey,
      value: base64Encode(deviceWrapped.cipherText),
    );
    await _storage.write(
      key: _kDeviceWrappedVaultNonce,
      value: base64Encode(deviceWrapped.nonce),
    );

    final recoveryBlob = RecoveryService.instance.createRecoveryBlob(vaultKey, recoveryKey);
    await _storage.write(
      key: _kRecoveryBlob,
      value: base64Encode(recoveryBlob.encryptedMasterKey),
    );
    await _storage.write(
      key: _kRecoveryNonce,
      value: base64Encode(recoveryBlob.nonce),
    );

    final encPhrase = CryptoCore.instance.encryptMetadata({'phrase': phrase}, vaultKey);
    await _storage.write(
      key: _kRecoveryPhraseEncrypted,
      value: base64Encode(encPhrase.cipherText),
    );
    await _storage.write(
      key: _kRecoveryPhraseNonce,
      value: base64Encode(encPhrase.nonce),
    );

    await _storage.write(key: _kKeyHierarchyVersion, value: '2');
  }

  Future<void> _migrateV1ToV2IfNeeded() async {
    final version = await _storage.read(key: _kKeyHierarchyVersion);
    final hasV2 = version == '2' &&
        await _storage.containsKey(key: _kDeviceKey) &&
        await _storage.containsKey(key: _kDeviceWrappedVaultKey) &&
        await _storage.containsKey(key: _kDeviceWrappedVaultNonce);
    if (hasV2) return;

    final rawV1 = await _storage.read(key: _kVaultKey) ??
        await _storage.read(key: _kLegacyMasterKey);
    if (rawV1 == null || rawV1.isEmpty) return;

    final legacyVaultKey = base64Decode(rawV1);
    final deviceKey = CryptoCore.instance.generateRandomKey();
    final deviceWrapped = CryptoCore.instance.wrapKey(legacyVaultKey, deviceKey);

    await _storage.write(key: _kDeviceKey, value: base64Encode(deviceKey));
    await _storage.write(
      key: _kDeviceWrappedVaultKey,
      value: base64Encode(deviceWrapped.cipherText),
    );
    await _storage.write(
      key: _kDeviceWrappedVaultNonce,
      value: base64Encode(deviceWrapped.nonce),
    );

    // Ensure recovery blob exists
    final existingBlob = await getRecoveryBlob();
    if (existingBlob == null) {
      final enc = await _storage.read(key: _kRecoveryPhraseEncrypted);
      final nonce = await _storage.read(key: _kRecoveryPhraseNonce);
      if (enc != null && nonce != null) {
        final decrypted = CryptoCore.instance.decryptMetadata(
          base64Decode(enc),
          base64Decode(nonce),
          legacyVaultKey,
        );
        final phrase = decrypted['phrase']?.toString() ?? '';
        if (phrase.isNotEmpty) {
          final recoveryKey = RecoveryService.instance.phraseToKey(phrase);
          final recoveryBlob =
              RecoveryService.instance.createRecoveryBlob(legacyVaultKey, recoveryKey);
          await _storage.write(
            key: _kRecoveryBlob,
            value: base64Encode(recoveryBlob.encryptedMasterKey),
          );
          await _storage.write(
            key: _kRecoveryNonce,
            value: base64Encode(recoveryBlob.nonce),
          );
        }
      }
    }

    // Verify unwrap succeeds before deleting raw v1 key
    final verified = CryptoCore.instance.unwrapKey(
      deviceWrapped.cipherText,
      deviceWrapped.nonce,
      deviceKey,
    );
    if (verified.length != legacyVaultKey.length) {
      throw StateError('v1 -> v2 key migration verification failed');
    }
    var diff = 0;
    for (int i = 0; i < verified.length; i++) {
      diff |= verified[i] ^ legacyVaultKey[i];
    }
    if (diff != 0) {
      throw StateError('v1 -> v2 key migration verification mismatch');
    }

    await _storage.write(key: _kKeyHierarchyVersion, value: '2');
    await _storage.delete(key: _kVaultKey);
    await _storage.delete(key: _kLegacyMasterKey);
  }

  /// Gets the recovery phrase decrypted using vaultKey
  Future<String> getRecoveryPhrase() async {
    final enc = await _storage.read(key: _kRecoveryPhraseEncrypted);
    final nonce = await _storage.read(key: _kRecoveryPhraseNonce);
    if (enc == null || nonce == null) return '';
    try {
      final vaultKey = await getVaultKey();
      final decrypted = CryptoCore.instance.decryptMetadata(
        base64Decode(enc),
        base64Decode(nonce),
        vaultKey,
      );
      return decrypted['phrase']?.toString() ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Gets the durable 32-byte vault key
  Future<Uint8List> getVaultKey() async {
    if (_cachedVaultKey != null) return _cachedVaultKey!;
    await CryptoCore.instance.init();
    await _migrateV1ToV2IfNeeded();

    final deviceKeyRaw = await _storage.read(key: _kDeviceKey);
    final wrappedRaw = await _storage.read(key: _kDeviceWrappedVaultKey);
    final nonceRaw = await _storage.read(key: _kDeviceWrappedVaultNonce);

    if (deviceKeyRaw != null && wrappedRaw != null && nonceRaw != null) {
      final key = CryptoCore.instance.unwrapKey(
        base64Decode(wrappedRaw),
        base64Decode(nonceRaw),
        base64Decode(deviceKeyRaw),
      );
      _cachedVaultKey = key;
      return key;
    }

    if (await hasExistingEncryptedData()) {
      _needsRecovery = true;
      throw const VaultRecoveryRequiredException(
        'Existing encrypted vault detected without vault key. Recovery required.',
      );
    }
    await initialize();
    return _cachedVaultKey!;
  }

  /// Backward compatibility alias for getVaultKey()
  Future<Uint8List> getMasterKey() => getVaultKey();

  /// Compatibility alias: single vault key replaces per-album keys
  Future<Uint8List> getOrCreateCollectionKey(String albumId) => getVaultKey();

  /// Compatibility alias for legacy code paths
  Future<Uint8List> rotateCollectionKey(String albumId) => getVaultKey();

  /// Legacy album key read-only path for the beta importer
  Future<Uint8List?> getLegacyAlbumKey(String albumId) async {
    final enc = await _storage.read(key: _kCollectionKeyPrefix + albumId);
    final nonce = await _storage.read(key: _kCollectionNoncePrefix + albumId);
    if (enc == null || nonce == null) return null;

    final vaultKey = await getVaultKey();
    try {
      return CryptoCore.instance.unwrapKey(
        base64Decode(enc),
        base64Decode(nonce),
        vaultKey,
      );
    } catch (_) {
      return null;
    }
  }

  /// Gets the stored recovery blob (encryptedMasterKey, nonce)
  Future<RecoveryBlob?> getRecoveryBlob() async {
    final enc = await _storage.read(key: _kRecoveryBlob);
    final nonce = await _storage.read(key: _kRecoveryNonce);
    if (enc == null || nonce == null) return null;
    return RecoveryBlob(
      encryptedMasterKey: base64Decode(enc),
      nonce: base64Decode(nonce),
    );
  }

  /// Restores vaultKey from recovery phrase
  Future<void> restoreFromRecoveryPhrase(String phrase) async {
    await CryptoCore.instance.init();
    final trimmed = phrase.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (!RecoveryService.instance.validatePhrase(trimmed)) {
      throw ArgumentError('Invalid 24-word recovery phrase');
    }
    final recoveryKey = RecoveryService.instance.phraseToKey(trimmed);
    final blob = await getRecoveryBlob();
    Uint8List recoveredKey;
    if (blob != null) {
      try {
        recoveredKey = RecoveryService.instance.recoverMasterKey(
          phrase: trimmed,
          encryptedMasterKey: blob.encryptedMasterKey,
          nonce: blob.nonce,
        );
      } catch (_) {
        throw const VaultDecryptionException();
      }
    } else {
      recoveredKey = recoveryKey;
      final verified = await _verifyCandidateKeyOnDisk(recoveredKey);
      if (!verified) {
        throw const VaultDecryptionException();
      }
    }

    await _storeWrappedVaultKeyV2(
      vaultKey: recoveredKey,
      recoveryKey: recoveryKey,
      phrase: trimmed,
    );
    _cachedVaultKey = recoveredKey;
    _needsRecovery = false;
  }

  /// Clears in-memory key cache
  void clearMemoryCache() {
    _cachedVaultKey = null;
    _needsRecovery = false;
  }

  /// Permanently deletes all vault keys and recovery blobs from secure storage.
  Future<void> wipeAll() async {
    _cachedVaultKey?.fillRange(0, _cachedVaultKey!.length, 0);
    clearMemoryCache();
    final all = await _storage.readAll();
    for (final k in all.keys) {
      if (k.startsWith('kioku_sec_')) {
        await _storage.delete(key: k);
      }
    }
  }
}
