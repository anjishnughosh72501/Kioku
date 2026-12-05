import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'crypto_core.dart';

/// Envelope v2:
/// - 4 bytes: Magic + version: [0x4B, 0x49, 0x4F, 0x02] ('KIO\x02')
/// - 2 bytes: Uint16 big-endian wrapped file key length
/// - N bytes: Wrapped file key
/// - 24 bytes: File key nonce
/// - Followed by secretstream chunks, each chunk framed by:
///     - 4 bytes: Uint32 big-endian chunk length
///     - chunk bytes
class EncryptedEnvelopeV2 {
  static const List<int> magicBytes = [0x4B, 0x49, 0x4F, 0x02]; // 'KIO\x02'
  static const List<int> v1MagicBytes = [0x4B, 0x49, 0x4F, 0x31]; // 'KIO1'
  static const int maxWrappedKeyBytes = 256;
  static const int maxChunkBytes = 16 * 1024 * 1024; // 16 MB

  /// Encrypts an input stream to [destinationFile] using Envelope v2 format.
  /// Writes atomically via a temporary file, flushes to disk, and renames.
  static Future<void> encryptStreamToFile({
    required Stream<Uint8List> inputStream,
    required File destinationFile,
    required Uint8List vaultKey,
  }) async {
    await CryptoCore.instance.init();

    final parent = destinationFile.parent;
    if (!parent.existsSync()) {
      parent.createSync(recursive: true);
    }

    final fileKey = CryptoCore.instance.generateRandomKey();
    final wrapped = CryptoCore.instance.wrapKey(fileKey, vaultKey);

    final suffix = Random().nextInt(0xFFFFFF).toRadixString(16).padLeft(6, '0');
    final tempFile = File('${destinationFile.path}.tmp.$suffix');
    final raf = await tempFile.open(mode: FileMode.writeOnly);
    try {
      // 1. Magic
      await raf.writeFrom(magicBytes);

      // 2. Wrapped file key length & bytes
      final keyLenBytes = ByteData(2)..setUint16(0, wrapped.cipherText.length);
      await raf.writeFrom(keyLenBytes.buffer.asUint8List());
      await raf.writeFrom(wrapped.cipherText);

      // 3. File key nonce (24 bytes)
      await raf.writeFrom(wrapped.nonce);

      // 4. SecretStream chunks
      final encryptedStream = CryptoCore.instance.encryptStream(inputStream, fileKey);
      await for (final chunk in encryptedStream) {
        final chunkLenBytes = ByteData(4)..setUint32(0, chunk.length);
        await raf.writeFrom(chunkLenBytes.buffer.asUint8List());
        await raf.writeFrom(chunk);
      }
      await raf.flush();
      await raf.close();
      await tempFile.rename(destinationFile.path);
    } catch (_) {
      try {
        await raf.close();
      } catch (_) {}
      try {
        if (await tempFile.exists()) {
          await tempFile.delete();
        }
      } catch (_) {}
      rethrow;
    }
  }

  /// Encrypts in-memory bytes into Envelope v2 bytes.
  static Future<Uint8List> encryptBytes({
    required Uint8List plainBytes,
    required Uint8List vaultKey,
  }) async {
    await CryptoCore.instance.init();

    final fileKey = CryptoCore.instance.generateRandomKey();
    final wrapped = CryptoCore.instance.wrapKey(fileKey, vaultKey);

    final encryptedStream = CryptoCore.instance.encryptStream(
      Stream.value(plainBytes),
      fileKey,
    );
    final chunks = await encryptedStream.toList();

    int totalSize = 4 + 2 + wrapped.cipherText.length + 24;
    for (final c in chunks) {
      totalSize += 4 + c.length;
    }

    final result = Uint8List(totalSize);
    final bdata = ByteData.sublistView(result);
    int offset = 0;

    result.setRange(offset, offset + 4, magicBytes);
    offset += 4;

    bdata.setUint16(offset, wrapped.cipherText.length);
    offset += 2;
    result.setRange(offset, offset + wrapped.cipherText.length, wrapped.cipherText);
    offset += wrapped.cipherText.length;

    result.setRange(offset, offset + 24, wrapped.nonce);
    offset += 24;

    for (final c in chunks) {
      bdata.setUint32(offset, c.length);
      offset += 4;
      result.setRange(offset, offset + c.length, c);
      offset += c.length;
    }

    return result;
  }

  /// Checks magic bytes and throws clear error if version 1 or invalid.
  static void validateMagic(Uint8List header) {
    if (header.length < 4) {
      throw const FormatException('Invalid blob: too short for envelope header');
    }
    if (header[0] == v1MagicBytes[0] &&
        header[1] == v1MagicBytes[1] &&
        header[2] == v1MagicBytes[2] &&
        header[3] == v1MagicBytes[3]) {
      throw const FormatException('Unsupported envelope version 1. Expected version 2.');
    }
    if (header[0] != magicBytes[0] ||
        header[1] != magicBytes[1] ||
        header[2] != magicBytes[2]) {
      throw const FormatException('Invalid blob: magic header does not match KIO');
    }
    if (header[3] != magicBytes[3]) {
      throw FormatException('Unsupported envelope version ${header[3]}. Expected version 2.');
    }
  }

  /// Opens a decrypted stream from [sourceFile].
  static Stream<Uint8List> openDecryptedStream({
    required File sourceFile,
    required Uint8List vaultKey,
  }) async* {
    await CryptoCore.instance.init();

    final raf = await sourceFile.open(mode: FileMode.read);
    try {
      final header = await raf.read(4);
      validateMagic(header);

      final keyLenBytes = await raf.read(2);
      if (keyLenBytes.length < 2) {
        throw const FormatException('Invalid envelope: truncated wrapped key length');
      }
      final keyLen = ByteData.sublistView(keyLenBytes).getUint16(0);
      if (keyLen == 0 || keyLen > maxWrappedKeyBytes) {
        throw FormatException('Invalid envelope: wrapped key length $keyLen out of bounds');
      }

      final wrappedFileKey = await raf.read(keyLen);
      if (wrappedFileKey.length < keyLen) {
        throw const FormatException('Invalid envelope: truncated wrapped file key');
      }

      final fileKeyNonce = await raf.read(24);
      if (fileKeyNonce.length < 24) {
        throw const FormatException('Invalid envelope: truncated file key nonce');
      }

      final fileKey = CryptoCore.instance.unwrapKey(
        wrappedFileKey,
        fileKeyNonce,
        vaultKey,
      );

      // Remaining bytes are framed chunks
      final position = await raf.position();
      await raf.close();

      final fileStream = sourceFile.openRead(position);
      final chunkStream = _parseFramedChunks(fileStream);
      final decrypted = CryptoCore.instance.decryptStream(chunkStream, fileKey);
      yield* decrypted;
    } catch (_) {
      try {
        await raf.close();
      } catch (_) {}
      rethrow;
    }
  }

  /// Decrypts [sourceFile] directly to an in-memory [Uint8List] (for images/thumbs).
  static Future<Uint8List> decryptToMemory({
    required File sourceFile,
    required Uint8List vaultKey,
  }) async {
    final stream = openDecryptedStream(sourceFile: sourceFile, vaultKey: vaultKey);
    final chunks = await stream.toList();
    final totalLen = chunks.fold<int>(0, (sum, c) => sum + c.length);
    final result = Uint8List(totalLen);
    int offset = 0;
    for (final c in chunks) {
      result.setRange(offset, offset + c.length, c);
      offset += c.length;
    }
    return result;
  }

  /// Decrypts in-memory envelope v2 bytes to plaintext bytes.
  static Future<Uint8List> decryptBytes({
    required Uint8List blob,
    required Uint8List vaultKey,
  }) async {
    await CryptoCore.instance.init();
    validateMagic(blob);

    final bdata = ByteData.sublistView(blob);
    int offset = 4;

    if (offset + 2 > blob.length) {
      throw const FormatException('Invalid envelope: truncated wrapped key length');
    }
    final keyLen = bdata.getUint16(offset);
    offset += 2;
    if (keyLen == 0 || keyLen > maxWrappedKeyBytes) {
      throw FormatException('Invalid envelope: wrapped key length $keyLen out of bounds');
    }
    if (offset + keyLen + 24 > blob.length) {
      throw const FormatException('Invalid envelope: truncated key or nonce');
    }

    final wrappedFileKey = Uint8List.sublistView(blob, offset, offset + keyLen);
    offset += keyLen;

    final fileKeyNonce = Uint8List.sublistView(blob, offset, offset + 24);
    offset += 24;

    final fileKey = CryptoCore.instance.unwrapKey(
      wrappedFileKey,
      fileKeyNonce,
      vaultKey,
    );

    final chunks = <Uint8List>[];
    while (offset + 4 <= blob.length) {
      final chunkLen = bdata.getUint32(offset);
      offset += 4;
      if (chunkLen == 0 || chunkLen > maxChunkBytes) {
        throw FormatException('Invalid envelope: chunk length $chunkLen out of bounds');
      }
      if (offset + chunkLen > blob.length) {
        throw const FormatException('Truncated chunk in envelope');
      }
      chunks.add(Uint8List.sublistView(blob, offset, offset + chunkLen));
      offset += chunkLen;
    }
    if (offset != blob.length) {
      throw const FormatException('Trailing truncated bytes in envelope');
    }

    final decStream = CryptoCore.instance.decryptStream(
      Stream.fromIterable(chunks),
      fileKey,
    );
    final decChunks = await decStream.toList();
    final totalLen = decChunks.fold<int>(0, (sum, c) => sum + c.length);
    final result = Uint8List(totalLen);
    int outOffset = 0;
    for (final c in decChunks) {
      result.setRange(outOffset, outOffset + c.length, c);
      outOffset += c.length;
    }
    return result;
  }

  /// Decrypts [sourceFile] into a temporary file on disk (for videos).
  /// Never loads full video into memory.
  static Future<File> decryptToTempFile({
    required File sourceFile,
    required File tempDestinationFile,
    required Uint8List vaultKey,
  }) async {
    final parent = tempDestinationFile.parent;
    if (!parent.existsSync()) {
      parent.createSync(recursive: true);
    }

    final decStream = openDecryptedStream(sourceFile: sourceFile, vaultKey: vaultKey);
    final sink = tempDestinationFile.openWrite();
    try {
      await for (final chunk in decStream) {
        sink.add(chunk);
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    return tempDestinationFile;
  }

  /// Stream parser for chunks framed with [uint32 length][chunk bytes].
  static Stream<Uint8List> _parseFramedChunks(Stream<List<int>> byteStream) async* {
    final buffer = BytesBuilder(copy: false);
    await for (final data in byteStream) {
      buffer.add(data);
      var bytes = buffer.takeBytes();
      var offset = 0;
      while (offset + 4 <= bytes.length) {
        final bdata = ByteData.sublistView(bytes, offset, offset + 4);
        final chunkLen = bdata.getUint32(0);
        if (chunkLen == 0 || chunkLen > maxChunkBytes) {
          throw FormatException('Invalid envelope: chunk length $chunkLen out of bounds');
        }
        if (offset + 4 + chunkLen <= bytes.length) {
          offset += 4;
          yield Uint8List.sublistView(bytes, offset, offset + chunkLen);
          offset += chunkLen;
        } else {
          break;
        }
      }
      if (offset < bytes.length) {
        buffer.add(bytes.sublist(offset));
      }
    }
    if (buffer.length > 0) {
      throw const FormatException('Truncated chunk at end of envelope');
    }
  }
}

/// Legacy alias for compatibility during migration phases.
@Deprecated('Legacy alias')
typedef EncryptedEnvelope = LegacyEnvelopeV1;

/// Legacy Envelope V1 reader, used ONLY by the beta importer.
class LegacyEnvelopeV1 {
  static const List<int> magicBytes = [0x4B, 0x49, 0x4F, 0x31]; // 'KIO1'

  final String objectId;
  final Uint8List wrappedFileKey;
  final Uint8List fileKeyNonce;
  final Uint8List encryptedMetadata;
  final Uint8List metadataNonce;
  final Uint8List? encryptedThumbnail;
  final Uint8List? thumbnailNonce;
  final List<Uint8List> cipherChunks;

  const LegacyEnvelopeV1({
    required this.objectId,
    required this.wrappedFileKey,
    required this.fileKeyNonce,
    required this.encryptedMetadata,
    required this.metadataNonce,
    this.encryptedThumbnail,
    this.thumbnailNonce,
    required this.cipherChunks,
  });

  /// Serializes the v1 envelope into a single binary blob (retained for legacy tests/migration)
  Uint8List toBlob() {
    final hasThumb = encryptedThumbnail != null &&
        encryptedThumbnail!.isNotEmpty &&
        thumbnailNonce != null;
    final thumbBytes = hasThumb ? encryptedThumbnail! : Uint8List(0);
    final thumbNonce = hasThumb ? thumbnailNonce! : Uint8List(0);

    int chunksTotalSize = 4;
    for (final c in cipherChunks) {
      chunksTotalSize += 4 + c.length;
    }

    final totalSize = 4 +
        2 +
        wrappedFileKey.length +
        fileKeyNonce.length +
        4 +
        encryptedMetadata.length +
        metadataNonce.length +
        1 +
        (hasThumb ? (4 + thumbBytes.length + thumbNonce.length) : 0) +
        chunksTotalSize;

    final result = Uint8List(totalSize);
    final bdata = ByteData.sublistView(result);
    int offset = 0;

    result.setRange(offset, offset + 4, magicBytes);
    offset += 4;

    bdata.setUint16(offset, wrappedFileKey.length);
    offset += 2;
    result.setRange(offset, offset + wrappedFileKey.length, wrappedFileKey);
    offset += wrappedFileKey.length;

    result.setRange(offset, offset + fileKeyNonce.length, fileKeyNonce);
    offset += fileKeyNonce.length;

    bdata.setUint32(offset, encryptedMetadata.length);
    offset += 4;
    result.setRange(offset, offset + encryptedMetadata.length, encryptedMetadata);
    offset += encryptedMetadata.length;

    result.setRange(offset, offset + metadataNonce.length, metadataNonce);
    offset += metadataNonce.length;

    bdata.setUint8(offset, hasThumb ? 1 : 0);
    offset += 1;
    if (hasThumb) {
      bdata.setUint32(offset, thumbBytes.length);
      offset += 4;
      result.setRange(offset, offset + thumbNonce.length, thumbNonce);
      offset += thumbNonce.length;
      result.setRange(offset, offset + thumbBytes.length, thumbBytes);
      offset += thumbBytes.length;
    }

    bdata.setUint32(offset, cipherChunks.length);
    offset += 4;
    for (final chunk in cipherChunks) {
      bdata.setUint32(offset, chunk.length);
      offset += 4;
      result.setRange(offset, offset + chunk.length, chunk);
      offset += chunk.length;
    }

    return result;
  }

  /// Deserializes a v1 envelope from an opaque binary blob
  static LegacyEnvelopeV1 fromBlob(Uint8List blob, {required String objectId}) {
    if (blob.length < 4) {
      throw const FormatException('Invalid blob: too short for magic bytes');
    }
    for (int i = 0; i < 4; i++) {
      if (blob[i] != magicBytes[i]) {
        throw const FormatException('Invalid blob: magic header does not match KIO1');
      }
    }

    final bdata = ByteData.sublistView(blob);
    int offset = 4;

    // 2. Wrapped file key
    final wrappedKeyLen = bdata.getUint16(offset);
    offset += 2;
    final wrappedFileKey = Uint8List.sublistView(blob, offset, offset + wrappedKeyLen);
    offset += wrappedKeyLen;

    // 3. File key nonce (24 bytes for secretbox)
    const nonceLen = 24;
    final fileKeyNonce = Uint8List.sublistView(blob, offset, offset + nonceLen);
    offset += nonceLen;

    // 4. Encrypted metadata
    final metadataLen = bdata.getUint32(offset);
    offset += 4;
    final encryptedMetadata = Uint8List.sublistView(blob, offset, offset + metadataLen);
    offset += metadataLen;

    // 5. Metadata nonce
    final metadataNonce = Uint8List.sublistView(blob, offset, offset + nonceLen);
    offset += nonceLen;

    // 6. Thumbnail
    final hasThumb = bdata.getUint8(offset) == 1;
    offset += 1;
    Uint8List? encryptedThumbnail;
    Uint8List? thumbNonce;
    if (hasThumb) {
      final thumbLen = bdata.getUint32(offset);
      offset += 4;
      thumbNonce = Uint8List.sublistView(blob, offset, offset + nonceLen);
      offset += nonceLen;
      encryptedThumbnail = Uint8List.sublistView(blob, offset, offset + thumbLen);
      offset += thumbLen;
    }

    // 7. Cipher chunks
    final chunkCount = bdata.getUint32(offset);
    offset += 4;
    final chunks = <Uint8List>[];
    for (int i = 0; i < chunkCount; i++) {
      final cLen = bdata.getUint32(offset);
      offset += 4;
      chunks.add(Uint8List.sublistView(blob, offset, offset + cLen));
      offset += cLen;
    }

    return LegacyEnvelopeV1(
      objectId: objectId,
      wrappedFileKey: wrappedFileKey,
      fileKeyNonce: fileKeyNonce,
      encryptedMetadata: encryptedMetadata,
      metadataNonce: metadataNonce,
      encryptedThumbnail: encryptedThumbnail,
      thumbnailNonce: thumbNonce,
      cipherChunks: chunks,
    );
  }
}
