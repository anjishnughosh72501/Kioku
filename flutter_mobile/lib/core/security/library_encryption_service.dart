/// Per-library encryption key lifecycle service built on verified [CryptoCore] primitives.
///
/// Manages symmetric 256-bit library keys and epoch metadata so library keys are
/// never sent in plaintext to Cloudflare. Member-specific asymmetric key sealing
/// (`crypto_box_seal`) is kept behind the [MemberKeySealer] interface so it can
/// be bound cleanly once the `sodium` plugin API is verified in a live Flutter build.
library;

import 'dart:convert';
import 'dart:typed_data';

import '../crypto/crypto_core.dart';

class WrappedLibraryKey {
  final String libraryId;
  final int epoch;
  final String cipherTextBase64;
  final String nonceBase64;

  const WrappedLibraryKey({
    required this.libraryId,
    required this.epoch,
    required this.cipherTextBase64,
    required this.nonceBase64,
  });

  Map<String, dynamic> toJson() => {
        'libraryId': libraryId,
        'epoch': epoch,
        'cipherText': cipherTextBase64,
        'nonce': nonceBase64,
      };

  factory WrappedLibraryKey.fromJson(Map<String, dynamic> json) {
    return WrappedLibraryKey(
      libraryId: json['libraryId'] as String,
      epoch: (json['epoch'] as num).toInt(),
      cipherTextBase64: json['cipherText'] as String,
      nonceBase64: json['nonce'] as String,
    );
  }
}

abstract interface class MemberKeySealer {
  /// Seals [plainLibraryKey] to [recipientPublicBoxKeyBase64] for transport via Cloudflare.
  Future<String> sealForMember({
    required Uint8List plainLibraryKey,
    required String recipientPublicBoxKeyBase64,
  });
}

abstract interface class EncryptionService {
  Uint8List generateLibraryKey();
  WrappedLibraryKey wrapForLocalVault({
    required String libraryId,
    required int epoch,
    required Uint8List plainLibraryKey,
    required Uint8List vaultKey,
  });
  Uint8List unwrapFromLocalVault({
    required WrappedLibraryKey wrapped,
    required Uint8List vaultKey,
  });
  Future<Map<String, String>> rotateForActiveMembers({
    required List<({String userId, String publicBoxKeyBase64})> activeMembers,
    required Uint8List newLibraryKey,
    required MemberKeySealer sealer,
  });
}

class SodiumLibraryEncryptionService implements EncryptionService {
  const SodiumLibraryEncryptionService();

  @override
  Uint8List generateLibraryKey() {
    return CryptoCore.instance.generateRandomKey();
  }

  @override
  WrappedLibraryKey wrapForLocalVault({
    required String libraryId,
    required int epoch,
    required Uint8List plainLibraryKey,
    required Uint8List vaultKey,
  }) {
    final wrapped = CryptoCore.instance.wrapKey(plainLibraryKey, vaultKey);
    return WrappedLibraryKey(
      libraryId: libraryId,
      epoch: epoch,
      cipherTextBase64: base64Encode(wrapped.cipherText),
      nonceBase64: base64Encode(wrapped.nonce),
    );
  }

  @override
  Uint8List unwrapFromLocalVault({
    required WrappedLibraryKey wrapped,
    required Uint8List vaultKey,
  }) {
    return CryptoCore.instance.unwrapKey(
      base64Decode(wrapped.cipherTextBase64),
      base64Decode(wrapped.nonceBase64),
      vaultKey,
    );
  }

  @override
  Future<Map<String, String>> rotateForActiveMembers({
    required List<({String userId, String publicBoxKeyBase64})> activeMembers,
    required Uint8List newLibraryKey,
    required MemberKeySealer sealer,
  }) async {
    final wrappedByUser = <String, String>{};
    for (final member in activeMembers) {
      wrappedByUser[member.userId] = await sealer.sealForMember(
        plainLibraryKey: newLibraryKey,
        recipientPublicBoxKeyBase64: member.publicBoxKeyBase64,
      );
    }
    return wrappedByUser;
  }
}
