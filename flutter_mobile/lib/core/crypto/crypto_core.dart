import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';
import 'package:sodium/sodium_sumo.dart';

class WrappedKey {
  final Uint8List cipherText;
  final Uint8List nonce;

  const WrappedKey({required this.cipherText, required this.nonce});
}

class CryptoCore {
  CryptoCore._();
  static final CryptoCore instance = CryptoCore._();

  SodiumSumo? _sodium;

  SodiumSumo get sodium {
    final s = _sodium;
    if (s == null) {
      throw StateError('CryptoCore not initialized. Call CryptoCore.instance.init() first.');
    }
    return s;
  }

  bool get isInitialized => _sodium != null;

  static DynamicLibrary _loadDefaultLibsodium() {
    if (Platform.isAndroid) {
      return DynamicLibrary.open('libsodium.so');
    }
    if (Platform.isIOS || Platform.isMacOS) {
      for (final path in const [
        'libsodium.dylib',
        '/opt/homebrew/lib/libsodium.dylib',
        '/usr/local/lib/libsodium.dylib',
      ]) {
        try {
          return DynamicLibrary.open(path);
        } catch (_) {}
      }
      return DynamicLibrary.process();
    }
    if (Platform.isLinux) {
      for (final path in const [
        'libsodium.so.23',
        'libsodium.so',
        '/usr/lib/x86_64-linux-gnu/libsodium.so.23',
        '/usr/lib/aarch64-linux-gnu/libsodium.so.23',
      ]) {
        try {
          return DynamicLibrary.open(path);
        } catch (_) {}
      }
    }
    if (Platform.isWindows) {
      return DynamicLibrary.open('libsodium.dll');
    }
    throw UnsupportedError('Unsupported platform: ${Platform.operatingSystem}');
  }

  Future<void> init([SodiumSumo? customSodium]) async {
    if (_sodium != null) return;
    _sodium = customSodium ?? await SodiumSumoInit.init(_loadDefaultLibsodium);
  }

  /// 256-bit random key (used for VaultKey, FileKey, RecoveryKey)
  Uint8List generateRandomKey() {
    return sodium.randombytes.buf(32);
  }

  /// Wrap a symmetric key or secret using crypto_secretbox_easy (XSalsa20-Poly1305)
  WrappedKey wrapKey(Uint8List plainKey, Uint8List wrappingKey) {
    final nonce = sodium.randombytes.buf(sodium.crypto.secretBox.nonceBytes);
    final secureWrappingKey = sodium.secureCopy(wrappingKey);
    try {
      final cipherText = sodium.crypto.secretBox.easy(
        message: plainKey,
        nonce: nonce,
        key: secureWrappingKey,
      );
      return WrappedKey(cipherText: cipherText, nonce: nonce);
    } finally {
      secureWrappingKey.dispose();
    }
  }

  /// Unwrap a symmetric key using crypto_secretbox_open_easy
  Uint8List unwrapKey(Uint8List cipherText, Uint8List nonce, Uint8List wrappingKey) {
    final secureWrappingKey = sodium.secureCopy(wrappingKey);
    try {
      return sodium.crypto.secretBox.openEasy(
        cipherText: cipherText,
        nonce: nonce,
        key: secureWrappingKey,
      );
    } finally {
      secureWrappingKey.dispose();
    }
  }

  /// Encrypt a stream of chunks via crypto_secretstream (chunked XChaCha20-Poly1305).
  /// Output stream contains secretstream header as the first chunk followed by cipher chunks.
  Stream<Uint8List> encryptStream(Stream<Uint8List> inputStream, Uint8List fileKey) {
    final secureKey = sodium.secureCopy(fileKey);
    bool isDisposed = false;
    void safeDispose() {
      if (!isDisposed) {
        isDisposed = true;
        secureKey.dispose();
      }
    }

    late StreamController<Uint8List> controller;
    StreamSubscription<Uint8List>? sub;

    controller = StreamController<Uint8List>(
      onListen: () {
        final outStream = sodium.crypto.secretStream.push(
          messageStream: inputStream,
          key: secureKey,
        );
        sub = outStream.listen(
          controller.add,
          onError: (err, st) {
            safeDispose();
            controller.addError(err, st);
          },
          onDone: () {
            safeDispose();
            controller.close();
          },
          cancelOnError: false,
        );
      },
      onCancel: () async {
        safeDispose();
        await sub?.cancel();
      },
    );
    return controller.stream;
  }

  /// Decrypt a stream of chunks via crypto_secretstream.
  /// Input stream must begin with the secretstream header as emitted by encryptStream.
  Stream<Uint8List> decryptStream(Stream<Uint8List> cipherStream, Uint8List fileKey) {
    final secureKey = sodium.secureCopy(fileKey);
    bool isDisposed = false;
    void safeDispose() {
      if (!isDisposed) {
        isDisposed = true;
        secureKey.dispose();
      }
    }

    late StreamController<Uint8List> controller;
    StreamSubscription<Uint8List>? sub;

    controller = StreamController<Uint8List>(
      onListen: () {
        final outStream = sodium.crypto.secretStream.pull(
          cipherStream: cipherStream,
          key: secureKey,
        );
        sub = outStream.listen(
          controller.add,
          onError: (err, st) {
            safeDispose();
            controller.addError(err, st);
          },
          onDone: () {
            safeDispose();
            controller.close();
          },
          cancelOnError: false,
        );
      },
      onCancel: () async {
        safeDispose();
        await sub?.cancel();
      },
    );
    return controller.stream;
  }

  /// Encrypt small byte payloads (e.g. thumbnail) using crypto_secretbox_easy
  WrappedKey encryptBytes(Uint8List plainBytes, Uint8List key) {
    return wrapKey(plainBytes, key);
  }

  /// Decrypt small byte payloads using crypto_secretbox_open_easy
  Uint8List decryptBytes(Uint8List cipherBytes, Uint8List nonce, Uint8List key) {
    return unwrapKey(cipherBytes, nonce, key);
  }

  /// Encrypt arbitrary metadata JSON dictionary with fileKey
  WrappedKey encryptMetadata(Map<String, dynamic> metadata, Uint8List fileKey) {
    final jsonStr = jsonEncode(metadata);
    final plainBytes = Uint8List.fromList(utf8.encode(jsonStr));
    return wrapKey(plainBytes, fileKey);
  }

  /// Decrypt metadata back to Map
  Map<String, dynamic> decryptMetadata(
    Uint8List cipherText,
    Uint8List nonce,
    Uint8List fileKey,
  ) {
    final plainBytes = unwrapKey(cipherText, nonce, fileKey);
    final jsonStr = utf8.decode(plainBytes);
    return jsonDecode(jsonStr) as Map<String, dynamic>;
  }

  /// Encrypt text with vault key, storing the 24-byte nonce prepended to the ciphertext.
  Uint8List encryptText(String text, Uint8List key) {
    final plainBytes = Uint8List.fromList(utf8.encode(text));
    final wrapped = wrapKey(plainBytes, key);
    final result = Uint8List(wrapped.nonce.length + wrapped.cipherText.length);
    result.setRange(0, wrapped.nonce.length, wrapped.nonce);
    result.setRange(wrapped.nonce.length, result.length, wrapped.cipherText);
    return result;
  }

  /// Hash a PIN/passphrase with libsodium Argon2id (crypto_pwhash_str).
  String hashPinArgon2id(String pin) {
    return sodium.crypto.pwhash.str(
      password: pin,
      opsLimit: sodium.crypto.pwhash.opsLimitInteractive,
      memLimit: sodium.crypto.pwhash.memLimitInteractive,
    );
  }

  /// Verify a PIN/passphrase against a stored Argon2id pwhash_str in constant time.
  bool verifyPinArgon2id(String pin, String storedHash) {
    return sodium.crypto.pwhash.strVerify(
      passwordHash: storedHash,
      password: pin,
    );
  }

  /// Constant-time byte-sequence comparison.
  bool constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (int i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  /// Decrypt text from a blob containing [24-byte nonce][ciphertext].
  String decryptText(Uint8List blob, Uint8List key) {
    const nonceLen = 24;
    if (blob.length < nonceLen) {
      throw const FormatException('Blob too short for nonce');
    }
    final nonce = Uint8List.sublistView(blob, 0, nonceLen);
    final cipherText = Uint8List.sublistView(blob, nonceLen);
    final plainBytes = unwrapKey(cipherText, nonce, key);
    return utf8.decode(plainBytes);
  }
}
