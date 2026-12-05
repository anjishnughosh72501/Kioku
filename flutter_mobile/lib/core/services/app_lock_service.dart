import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

import 'package:flutter_mobile/core/crypto/crypto_core.dart';
import 'package:flutter_mobile/core/crypto/key_store.dart';
import 'package:flutter_mobile/core/crypto/recovery_service.dart';

/// Service responsible for managing app-resume lock, Argon2id PIN authentication,
/// secure lockout persistence, optional biometrics, and vault-verified recovery.
///
/// Threat model:
/// - Protects the app UI against casual access on an unlocked device.
/// - Does NOT protect against a rooted/compromised OS or someone with direct
///   access to Keystore/Keychain if the device itself has no OS screen lock.
class AppLockService with WidgetsBindingObserver {
  AppLockService._();
  static final AppLockService instance = AppLockService._();

  static const String _keyLockEnabled = 'kioku_app_lock_enabled';
  static const String _keyPinHash = 'kioku_app_lock_pin_hash';
  static const String _keyPinHashVersion = 'kioku_app_lock_pin_hash_version';
  static const String _keyPinSalt = 'kioku_app_lock_pin_salt';
  static const String _keyPinLength = 'kioku_app_lock_pin_length';
  static const String _keyGraceSeconds = 'kioku_app_lock_grace_seconds';
  static const String _keyFailedAttempts = 'kioku_app_lock_failed_attempts';
  static const String _keyLockoutUntil = 'kioku_app_lock_lockout_until';
  static const String _keyBiometricEnabled = 'kioku_app_lock_biometric_enabled';

  ISecureStorageProvider _secureStorage = FlutterSecureStorageWrapper(
    const FlutterSecureStorage(
      aOptions: AndroidOptions(encryptedSharedPreferences: true),
      iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
    ),
  );

  final LocalAuthentication _localAuth = LocalAuthentication();

  Future<bool> Function()? canCheckBiometricsProvider;
  Future<bool> Function()? biometricAuthenticator;

  bool _initialized = false;
  bool _isEnabled = false;
  bool _biometricEnabled = false;
  int _graceSeconds = 0;
  int? _pinLength;
  DateTime? _backgroundedTime;
  int _failedAttempts = 0;
  DateTime? _lockoutUntil;

  final ValueNotifier<bool> isLockedNotifier = ValueNotifier<bool>(false);
  Future<void> Function()? onLock;

  bool get isEnabled => _isEnabled;
  bool get isLocked => isLockedNotifier.value;
  bool get biometricEnabled => _biometricEnabled;
  int get graceSeconds => _graceSeconds;
  int? get pinLength => _pinLength;
  int get failedAttempts => _failedAttempts;

  bool get isLockedOut {
    if (_lockoutUntil == null) return false;
    if (DateTime.now().isBefore(_lockoutUntil!)) {
      return true;
    }
    _lockoutUntil = null;
    return false;
  }

  int get lockoutRemainingSeconds {
    if (_lockoutUntil == null) return 0;
    final diff = _lockoutUntil!.difference(DateTime.now()).inSeconds;
    return diff > 0 ? diff : 0;
  }

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    _isEnabled = (await _secureStorage.read(key: _keyLockEnabled)) == 'true';
    _biometricEnabled =
        (await _secureStorage.read(key: _keyBiometricEnabled)) == 'true';
    _graceSeconds =
        int.tryParse(await _secureStorage.read(key: _keyGraceSeconds) ?? '') ?? 0;
    _pinLength =
        int.tryParse(await _secureStorage.read(key: _keyPinLength) ?? '');
    _failedAttempts =
        int.tryParse(await _secureStorage.read(key: _keyFailedAttempts) ?? '') ?? 0;

    final lockoutRaw = await _secureStorage.read(key: _keyLockoutUntil);
    final lockoutEpoch = int.tryParse(lockoutRaw ?? '');
    if (lockoutEpoch != null) {
      _lockoutUntil = DateTime.fromMillisecondsSinceEpoch(lockoutEpoch);
      if (!isLockedOut) {
        _lockoutUntil = null;
        await _secureStorage.delete(key: _keyLockoutUntil);
      }
    }

    // Check if PIN actually exists
    final pinHash = await _secureStorage.read(key: _keyPinHash);
    if (_isEnabled && (pinHash == null || pinHash.isEmpty)) {
      _isEnabled = false;
      await _secureStorage.write(key: _keyLockEnabled, value: 'false');
    }

    if (_isEnabled) {
      lock();
    }

    WidgetsBinding.instance.addObserver(this);
  }

  @visibleForTesting
  void resetForTesting({ISecureStorageProvider? storage}) {
    WidgetsBinding.instance.removeObserver(this);
    if (storage != null) {
      _secureStorage = storage;
    } else {
      _secureStorage = FlutterSecureStorageWrapper(
        const FlutterSecureStorage(
          aOptions: AndroidOptions(encryptedSharedPreferences: true),
          iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
        ),
      );
    }
    _initialized = false;
    _isEnabled = false;
    _biometricEnabled = false;
    _graceSeconds = 0;
    _pinLength = null;
    _backgroundedTime = null;
    _failedAttempts = 0;
    _lockoutUntil = null;
    isLockedNotifier.value = false;
    onLock = null;
    canCheckBiometricsProvider = null;
    biometricAuthenticator = null;
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_isEnabled) return;

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _backgroundedTime ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      if (_backgroundedTime != null) {
        final elapsed = DateTime.now().difference(_backgroundedTime!).inSeconds;
        _backgroundedTime = null;
        if (elapsed >= _graceSeconds) {
          lock();
        }
      }
    }
  }

  void lock() {
    if (_isEnabled) {
      isLockedNotifier.value = true;
      final cb = onLock;
      if (cb != null) {
        cb();
      }
    }
  }

  void unlock() {
    isLockedNotifier.value = false;
  }

  Future<bool> hasPin() async {
    final hash = await _secureStorage.read(key: _keyPinHash);
    return hash != null && hash.isNotEmpty;
  }

  String _legacyHashPin(String pin, String salt) {
    final bytes = utf8.encode('$salt:$pin');
    return sha256.convert(bytes).toString();
  }

  Future<void> setPin(String pin) async {
    await CryptoCore.instance.init();
    final hash = CryptoCore.instance.hashPinArgon2id(pin);

    await _secureStorage.write(key: _keyPinHash, value: hash);
    await _secureStorage.write(key: _keyPinHashVersion, value: 'argon2id');
    await _secureStorage.delete(key: _keyPinSalt);
    await _secureStorage.write(
      key: _keyPinLength,
      value: pin.length.toString(),
    );
    await _secureStorage.write(key: _keyLockEnabled, value: 'true');

    _isEnabled = true;
    _pinLength = pin.length;
  }

  Future<bool> verifyPin(String pin) async {
    if (isLockedOut) return false;
    await CryptoCore.instance.init();

    final storedHash = await _secureStorage.read(key: _keyPinHash);
    if (storedHash == null || storedHash.isEmpty) return false;

    final version = await _secureStorage.read(key: _keyPinHashVersion);
    bool matches = false;
    bool needsUpgrade = false;

    if (version == 'argon2id' || storedHash.startsWith(r'$argon2')) {
      matches = CryptoCore.instance.verifyPinArgon2id(pin, storedHash);
    } else {
      final salt = await _secureStorage.read(key: _keyPinSalt);
      if (salt != null) {
        final computed = _legacyHashPin(pin, salt);
        matches = CryptoCore.instance.constantTimeEquals(
          utf8.encode(computed),
          utf8.encode(storedHash),
        );
        needsUpgrade = matches;
      }
    }

    if (matches) {
      _failedAttempts = 0;
      _lockoutUntil = null;
      await _secureStorage.delete(key: _keyFailedAttempts);
      await _secureStorage.delete(key: _keyLockoutUntil);
      if (needsUpgrade) {
        await setPin(pin);
      }
      unlock();
      return true;
    } else {
      _failedAttempts++;
      await _secureStorage.write(
        key: _keyFailedAttempts,
        value: _failedAttempts.toString(),
      );

      int lockoutSec = 0;
      if (_failedAttempts >= 10) {
        lockoutSec = 300;
      } else if (_failedAttempts >= 8) {
        lockoutSec = 60;
      } else if (_failedAttempts >= 5) {
        lockoutSec = 30;
      }

      if (lockoutSec > 0) {
        _lockoutUntil = DateTime.now().add(Duration(seconds: lockoutSec));
        await _secureStorage.write(
          key: _keyLockoutUntil,
          value: _lockoutUntil!.millisecondsSinceEpoch.toString(),
        );
      }
      return false;
    }
  }

  Future<bool> canUseBiometrics() async {
    if (canCheckBiometricsProvider != null) {
      return await canCheckBiometricsProvider!();
    }
    try {
      return await _localAuth.canCheckBiometrics ||
          await _localAuth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    _biometricEnabled = enabled;
    await _secureStorage.write(
      key: _keyBiometricEnabled,
      value: enabled ? 'true' : 'false',
    );
  }

  Future<bool> unlockWithBiometrics() async {
    if (!_isEnabled || !_biometricEnabled || isLockedOut) return false;
    bool ok = false;
    try {
      if (biometricAuthenticator != null) {
        ok = await biometricAuthenticator!();
      } else {
        ok = await _localAuth.authenticate(
          localizedReason: 'Unlock Kioku',
          options: const AuthenticationOptions(
            biometricOnly: true,
            stickyAuth: true,
          ),
        );
      }
    } catch (_) {
      return false;
    }

    if (ok) {
      _failedAttempts = 0;
      _lockoutUntil = null;
      await _secureStorage.delete(key: _keyFailedAttempts);
      await _secureStorage.delete(key: _keyLockoutUntil);
      unlock();
      return true;
    }
    return false;
  }

  Future<bool> disableLock(String currentPin) async {
    final valid = await verifyPin(currentPin);
    if (!valid) return false;

    _isEnabled = false;
    _biometricEnabled = false;
    _pinLength = null;
    await _secureStorage.write(key: _keyLockEnabled, value: 'false');
    await _secureStorage.delete(key: _keyBiometricEnabled);
    await _secureStorage.delete(key: _keyPinLength);
    await _secureStorage.delete(key: _keyPinHash);
    await _secureStorage.delete(key: _keyPinHashVersion);
    await _secureStorage.delete(key: _keyPinSalt);
    unlock();
    return true;
  }

  Future<bool> resetWithRecoveryPhrase({
    required String phrase,
    required String newPin,
    KeyStore? keyStore,
  }) async {
    final normalized = phrase.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    final isValidPhrase = RecoveryService.instance.validatePhrase(normalized);
    if (!isValidPhrase) return false;

    final ks = keyStore ?? KeyStore.instance;
    bool matchesVault = false;
    try {
      final blob = await ks.getRecoveryBlob();
      if (blob != null) {
        RecoveryService.instance.recoverMasterKey(
          phrase: normalized,
          encryptedMasterKey: blob.encryptedMasterKey,
          nonce: blob.nonce,
        );
        matchesVault = true;
      } else if (await ks.hasVaultKey()) {
        final storedPhrase = await ks.getRecoveryPhrase();
        if (storedPhrase.isNotEmpty) {
          matchesVault = storedPhrase.trim().toLowerCase() == normalized;
        } else {
          final candidateKey = RecoveryService.instance.phraseToKey(normalized);
          final vaultKey = await ks.getVaultKey();
          matchesVault = CryptoCore.instance.constantTimeEquals(
            candidateKey,
            vaultKey,
          );
        }
      } else {
        await ks.restoreFromRecoveryPhrase(normalized);
        matchesVault = true;
      }
    } catch (_) {
      return false;
    }

    if (!matchesVault) return false;

    _failedAttempts = 0;
    _lockoutUntil = null;
    await _secureStorage.delete(key: _keyFailedAttempts);
    await _secureStorage.delete(key: _keyLockoutUntil);

    await setPin(newPin);
    unlock();
    return true;
  }

  Future<void> setGraceSeconds(int seconds) async {
    _graceSeconds = seconds;
    await _secureStorage.write(
      key: _keyGraceSeconds,
      value: seconds.toString(),
    );
  }

  /// Permanently deletes all App Lock keys and resets lock state.
  Future<void> wipeAll() async {
    for (final k in const [
      _keyLockEnabled,
      _keyPinHash,
      _keyPinHashVersion,
      _keyPinSalt,
      _keyPinLength,
      _keyGraceSeconds,
      _keyFailedAttempts,
      _keyLockoutUntil,
      _keyBiometricEnabled,
    ]) {
      await _secureStorage.delete(key: k);
    }
    _isEnabled = false;
    _biometricEnabled = false;
    _graceSeconds = 0;
    _pinLength = null;
    _failedAttempts = 0;
    _lockoutUntil = null;
    _backgroundedTime = null;
    isLockedNotifier.value = false;
  }
}
