/// Streaming, backpressure-aware, resumable chunked P2P transfer engine
/// operating over any [PeerDataChannel].
///
/// Protocol framing:
/// - Control messages: JSON text frames (`REQ_VARIANT`, `ACK_VARIANT`, `COMPLETE`, `CANCEL`, `ERROR`)
/// - Data frames: binary frame = [4-byte big-endian uint32 chunkIndex][payloadBytes]
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

import '../../../core/errors/app_exceptions.dart';
import '../domain/services/peer_connection_service.dart';
import 'webrtc_config.dart';

class TransferCancelledException extends KiokuException {
  const TransferCancelledException([super.message = 'Transfer cancelled.']);
}

class TransferCancelToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;

  void cancel() => _cancelled = true;
}

class TransferProgressUpdate {
  final String variantId;
  final int bytesTransferred;
  final int totalBytes;
  final int chunkIndex;

  const TransferProgressUpdate({
    required this.variantId,
    required this.bytesTransferred,
    required this.totalBytes,
    required this.chunkIndex,
  });

  double get fraction =>
      totalBytes > 0 ? (bytesTransferred / totalBytes).clamp(0.0, 1.0) : 0.0;
}

class TransferProtocol {
  TransferProtocol._();

  static Uint8List encodeChunkFrame(int chunkIndex, Uint8List payload) {
    final frame = Uint8List(4 + payload.length);
    ByteData.sublistView(frame).setUint32(0, chunkIndex, Endian.big);
    frame.setRange(4, frame.length, payload);
    return frame;
  }

  static ({int chunkIndex, Uint8List payload}) decodeChunkFrame(Uint8List frame) {
    if (frame.length < 4) {
      throw const IntegrityException('Truncated transfer chunk frame.');
    }
    final index = ByteData.sublistView(frame).getUint32(0, Endian.big);
    final payload = Uint8List.sublistView(frame, 4);
    return (chunkIndex: index, payload: payload);
  }
}

class ChunkedTransferEngine {
  final int chunkSizeBytes;
  final int highWaterBytes;
  final int lowWaterBytes;

  final Set<String> _activeReceives = {};

  ChunkedTransferEngine({
    this.chunkSizeBytes = WebRtcConfig.defaultChunkSizeBytes,
    this.highWaterBytes = WebRtcConfig.backpressureHighWaterBytes,
    this.lowWaterBytes = WebRtcConfig.backpressureLowWaterBytes,
  });

  bool isReceiving(String variantId) => _activeReceives.contains(variantId);

  /// Streams an encrypted local file over [channel] starting at [offsetChunk],
  /// honoring DataChannel backpressure without loading the entire file in RAM.
  Future<void> sendVariantFile({
    required PeerDataChannel channel,
    required String variantId,
    required File encryptedFile,
    int offsetChunk = 0,
    TransferCancelToken? cancelToken,
    void Function(TransferProgressUpdate)? onProgress,
  }) async {
    if (!await encryptedFile.exists()) {
      await channel.sendText(jsonEncode({
        'type': 'ERROR',
        'variantId': variantId,
        'code': 'NOT_FOUND',
        'message': 'Requested variant is not available on this peer.',
      }));
      throw VariantNotFoundException('Local encrypted file missing: ${encryptedFile.path}');
    }

    final totalBytes = await encryptedFile.length();
    final contentHash = (await crypto.sha256.bind(encryptedFile.openRead()).first).toString();
    final totalChunks = (totalBytes / chunkSizeBytes).ceil();

    await channel.sendText(jsonEncode({
      'type': 'ACK_VARIANT',
      'variantId': variantId,
      'totalBytes': totalBytes,
      'chunkSize': chunkSizeBytes,
      'totalChunks': totalChunks,
      'contentHash': contentHash,
    }));

    final raf = await encryptedFile.open(mode: FileMode.read);
    try {
      int chunkIndex = offsetChunk;
      int offsetBytes = chunkIndex * chunkSizeBytes;
      if (offsetBytes < totalBytes) {
        await raf.setPosition(offsetBytes);
      }

      while (offsetBytes < totalBytes) {
        if (cancelToken?.isCancelled == true) {
          await channel.sendText(jsonEncode({
            'type': 'CANCEL',
            'variantId': variantId,
          }));
          throw const TransferCancelledException();
        }
        if (channel.bufferedAmount >= highWaterBytes) {
          await channel.waitForDrain(lowWaterBytes);
        }

        final remaining = totalBytes - offsetBytes;
        final toRead = remaining < chunkSizeBytes ? remaining : chunkSizeBytes;
        final chunk = await raf.read(toRead);
        if (chunk.isEmpty) break;

        await channel.sendBinary(TransferProtocol.encodeChunkFrame(chunkIndex, chunk));
        offsetBytes += chunk.length;
        chunkIndex++;
        onProgress?.call(TransferProgressUpdate(
          variantId: variantId,
          bytesTransferred: offsetBytes,
          totalBytes: totalBytes,
          chunkIndex: chunkIndex,
        ));
      }

      await channel.sendText(jsonEncode({
        'type': 'COMPLETE',
        'variantId': variantId,
      }));
    } finally {
      await raf.close();
    }
  }

  /// Receives a chunked encrypted variant into [tempPartFile], resuming from the
  /// last full verified chunk offset, verifying SHA-256, and atomically moving
  /// the completed file to [destinationFile].
  Future<String> receiveVariantFile({
    required PeerDataChannel channel,
    required String variantId,
    required File tempPartFile,
    required File destinationFile,
    String? expectedSha256,
    Duration timeout = const Duration(seconds: 30),
    TransferCancelToken? cancelToken,
    void Function(TransferProgressUpdate)? onProgress,
  }) async {
    if (!_activeReceives.add(variantId)) {
      throw StateError('A transfer for variant $variantId is already in progress.');
    }

    RandomAccessFile? raf;
    StreamSubscription<PeerChannelMessage>? sub;
    final completer = Completer<String>();
    int totalBytes = 0;
    int chunkSize = chunkSizeBytes;
    int bytesWritten = 0;
    String announcedHash = '';

    try {
      if (!await tempPartFile.parent.exists()) {
        await tempPartFile.parent.create(recursive: true);
      }

      // Resume only on a whole chunk boundary.
      final existingLen = await tempPartFile.exists() ? await tempPartFile.length() : 0;
      final resumeChunk = existingLen ~/ chunkSizeBytes;
      final resumeOffset = resumeChunk * chunkSizeBytes;
      bytesWritten = resumeOffset;

      raf = await tempPartFile.open(mode: FileMode.writeOnlyAppend);
      if (existingLen != resumeOffset) {
        await raf.truncate(resumeOffset);
      }

      await channel.sendText(jsonEncode({
        'type': 'REQ_VARIANT',
        'variantId': variantId,
        'offsetChunk': resumeChunk,
      }));

      Timer? idleTimer;
      void resetTimer() {
        idleTimer?.cancel();
        idleTimer = Timer(timeout, () {
          if (!completer.isCompleted) {
            completer.completeError(
              const PeerUnreachableException(WebRtcConfig.directConnectionFailureMessage),
            );
          }
        });
      }

      resetTimer();

      Future<void> messageQueue = Future<void>.value();

      sub = channel.messages.listen(
        (msg) {
          messageQueue = messageQueue.then((_) async {
            if (completer.isCompleted) return;
            resetTimer();
            if (cancelToken?.isCancelled == true) {
              completer.completeError(const TransferCancelledException());
              return;
            }

            if (!msg.isBinary && msg.text != null) {
              try {
                final ctrl = jsonDecode(msg.text!) as Map<String, dynamic>;
                final type = ctrl['type'] as String?;
                if (type == 'ACK_VARIANT' && ctrl['variantId'] == variantId) {
                  totalBytes = (ctrl['totalBytes'] as num).toInt();
                  chunkSize = (ctrl['chunkSize'] as num).toInt();
                  announcedHash = (ctrl['contentHash'] as String?) ?? '';
                  if (expectedSha256 != null &&
                      announcedHash.isNotEmpty &&
                      expectedSha256 != announcedHash) {
                    completer.completeError(
                      const IntegrityException('Peer variant hash does not match manifest.'),
                    );
                  }
                } else if (type == 'COMPLETE' && ctrl['variantId'] == variantId) {
                  idleTimer?.cancel();
                  await raf?.flush();
                  await raf?.close();
                  raf = null;

                  final actualHash =
                      (await crypto.sha256.bind(tempPartFile.openRead()).first).toString();
                  final targetHash = expectedSha256 ?? announcedHash;
                  if (targetHash.isNotEmpty && actualHash != targetHash) {
                    // Corrupted transfer: discard bad partial file so retry starts clean.
                    try {
                      await tempPartFile.delete();
                    } catch (_) {}
                    if (!completer.isCompleted) {
                      completer.completeError(
                        const IntegrityException(
                          'Transferred file failed integrity verification.',
                        ),
                      );
                    }
                    return;
                  }

                  // Atomic commit into permanent app-private directory.
                  if (!await destinationFile.parent.exists()) {
                    await destinationFile.parent.create(recursive: true);
                  }
                  if (await destinationFile.exists()) {
                    await destinationFile.delete();
                  }
                  await tempPartFile.rename(destinationFile.path);
                  if (!completer.isCompleted) {
                    completer.complete(actualHash);
                  }
                } else if (type == 'CANCEL') {
                  idleTimer?.cancel();
                  if (!completer.isCompleted) {
                    completer.completeError(const TransferCancelledException());
                  }
                } else if (type == 'ERROR') {
                  idleTimer?.cancel();
                  if (!completer.isCompleted) {
                    completer.completeError(
                      PeerUnreachableException(
                        (ctrl['message'] as String?) ?? 'Peer reported transfer error.',
                      ),
                    );
                  }
                }
              } catch (e) {
                if (!completer.isCompleted) completer.completeError(e);
              }
              return;
            }

            if (msg.isBinary && msg.binary != null) {
              try {
                final decoded = TransferProtocol.decodeChunkFrame(msg.binary!);
                final writePos = decoded.chunkIndex * chunkSize;
                await raf?.setPosition(writePos);
                await raf?.writeFrom(decoded.payload);
                final endPos = writePos + decoded.payload.length;
                if (endPos > bytesWritten) bytesWritten = endPos;
                onProgress?.call(TransferProgressUpdate(
                  variantId: variantId,
                  bytesTransferred: bytesWritten,
                  totalBytes: totalBytes,
                  chunkIndex: decoded.chunkIndex + 1,
                ));
              } catch (e) {
                if (!completer.isCompleted) completer.completeError(e);
              }
            }
          });
        },
        onError: (Object err, StackTrace st) {
          idleTimer?.cancel();
          if (!completer.isCompleted) completer.completeError(err, st);
        },
        onDone: () {
          idleTimer?.cancel();
          if (!completer.isCompleted) {
            completer.completeError(
              const PeerUnreachableException(WebRtcConfig.directConnectionFailureMessage),
            );
          }
        },
      );

      final verifiedHash = await completer.future;
      idleTimer?.cancel();
      return verifiedHash;
    } finally {
      await sub?.cancel();
      await raf?.close();
      _activeReceives.remove(variantId);
    }
  }
}
