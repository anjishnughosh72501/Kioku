import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:flutter_mobile/core/errors/app_exceptions.dart';
import 'package:flutter_mobile/features/transfers/data/chunked_transfer_engine.dart';
import 'package:flutter_mobile/features/transfers/domain/services/peer_connection_service.dart';

class _LoopbackChannel implements PeerDataChannel {
  final StreamController<PeerChannelMessage> _inbound = StreamController.broadcast();
  _LoopbackChannel? peer;
  int _buffered = 0;
  bool _open = true;
  bool corruptFirstBinary = false;
  bool _didCorrupt = false;
  void Function(int chunkIndex)? onSend;

  @override
  Stream<PeerChannelMessage> get messages => _inbound.stream;

  @override
  int get bufferedAmount => _buffered;

  @override
  bool get isOpen => _open;

  @override
  Future<void> sendText(String text) async {
    peer?._inbound.add(PeerChannelMessage.text(text));
  }

  @override
  Future<void> sendBinary(Uint8List data) async {
    final copy = Uint8List.fromList(data);
    if (corruptFirstBinary && !_didCorrupt && copy.length > 4) {
      copy[4] ^= 0xFF;
      _didCorrupt = true;
    }
    onSend?.call(TransferProtocol.decodeChunkFrame(copy).chunkIndex);
    peer?._inbound.add(PeerChannelMessage.binary(copy));
  }

  @override
  Future<void> waitForDrain(int lowWaterMarkBytes) async {
    _buffered = 0;
  }

  @override
  Future<void> close() async {
    _open = false;
    await _inbound.close();
  }

  static (_LoopbackChannel, _LoopbackChannel) createPair() {
    final a = _LoopbackChannel();
    final b = _LoopbackChannel();
    a.peer = b;
    b.peer = a;
    return (a, b);
  }
}

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('kioku_phase4_p2p_');
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  group('Phase 4 — Chunked P2P Transfer Engine', () {
    test('transfers file in chunks, verifies SHA-256, and commits atomically', () async {
      final (senderCh, receiverCh) = _LoopbackChannel.createPair();
      final payload = Uint8List.fromList(List<int>.generate(1024 * 10 + 321, (i) => i % 251));
      final sourceFile = File(p.join(tempDir.path, 'src.enc'))..writeAsBytesSync(payload);
      final partFile = File(p.join(tempDir.path, 'tmp', 'job1.part'));
      final destFile = File(p.join(tempDir.path, 'dst', 'var1.enc'));
      final expectedHash = crypto.sha256.convert(payload).toString();

      final engine = ChunkedTransferEngine(chunkSizeBytes: 2048);

      // Listen for REQ_VARIANT on sender side.
      senderCh.messages.listen((msg) {
        if (!msg.isBinary && msg.text != null) {
          final ctrl = jsonDecode(msg.text!) as Map<String, dynamic>;
          if (ctrl['type'] == 'REQ_VARIANT') {
            engine.sendVariantFile(
              channel: senderCh,
              variantId: ctrl['variantId'] as String,
              encryptedFile: sourceFile,
              offsetChunk: (ctrl['offsetChunk'] as num).toInt(),
            );
          }
        }
      });

      final verifiedHash = await engine.receiveVariantFile(
        channel: receiverCh,
        variantId: 'var1',
        tempPartFile: partFile,
        destinationFile: destFile,
        expectedSha256: expectedHash,
      );

      expect(verifiedHash, expectedHash);
      expect(await destFile.readAsBytes(), payload);
      expect(partFile.existsSync(), isFalse);
      await senderCh.close();
      await receiverCh.close();
    });

    test('resumes transfer from last full chunk offset', () async {
      final (senderCh, receiverCh) = _LoopbackChannel.createPair();
      final sentChunks = <int>[];
      senderCh.onSend = sentChunks.add;

      final payload = Uint8List.fromList(List<int>.generate(8192, (i) => (i * 3) % 256));
      final sourceFile = File(p.join(tempDir.path, 'src_resume.enc'))..writeAsBytesSync(payload);
      final partFile = File(p.join(tempDir.path, 'tmp', 'resume.part'));
      partFile.parent.createSync(recursive: true);
      // Pre-populate first 2 chunks (4096 bytes) + 123 stray bytes from interrupted write.
      partFile.writeAsBytesSync(payload.sublist(0, 4096 + 123));
      final destFile = File(p.join(tempDir.path, 'dst', 'var_resume.enc'));
      final expectedHash = crypto.sha256.convert(payload).toString();

      final engine = ChunkedTransferEngine(chunkSizeBytes: 2048);
      senderCh.messages.listen((msg) {
        if (!msg.isBinary && msg.text != null) {
          final ctrl = jsonDecode(msg.text!) as Map<String, dynamic>;
          if (ctrl['type'] == 'REQ_VARIANT') {
            engine.sendVariantFile(
              channel: senderCh,
              variantId: ctrl['variantId'] as String,
              encryptedFile: sourceFile,
              offsetChunk: (ctrl['offsetChunk'] as num).toInt(),
            );
          }
        }
      });

      final verifiedHash = await engine.receiveVariantFile(
        channel: receiverCh,
        variantId: 'var_resume',
        tempPartFile: partFile,
        destinationFile: destFile,
        expectedSha256: expectedHash,
      );

      expect(verifiedHash, expectedHash);
      expect(sentChunks, [2, 3]); // Resumed from chunk 2; did not re-send 0 or 1.
      expect(await destFile.readAsBytes(), payload);
      await senderCh.close();
      await receiverCh.close();
    });

    test('rejects corrupted chunk and does not commit destination file', () async {
      final (senderCh, receiverCh) = _LoopbackChannel.createPair();
      senderCh.corruptFirstBinary = true;

      final payload = Uint8List.fromList(List<int>.generate(4096, (i) => i % 256));
      final sourceFile = File(p.join(tempDir.path, 'src_bad.enc'))..writeAsBytesSync(payload);
      final partFile = File(p.join(tempDir.path, 'tmp', 'bad.part'));
      final destFile = File(p.join(tempDir.path, 'dst', 'var_bad.enc'));
      final expectedHash = crypto.sha256.convert(payload).toString();

      final engine = ChunkedTransferEngine(chunkSizeBytes: 2048);
      senderCh.messages.listen((msg) {
        if (!msg.isBinary && msg.text != null) {
          final ctrl = jsonDecode(msg.text!) as Map<String, dynamic>;
          if (ctrl['type'] == 'REQ_VARIANT') {
            engine.sendVariantFile(
              channel: senderCh,
              variantId: ctrl['variantId'] as String,
              encryptedFile: sourceFile,
            );
          }
        }
      });

      await expectLater(
        () => engine.receiveVariantFile(
          channel: receiverCh,
          variantId: 'var_bad',
          tempPartFile: partFile,
          destinationFile: destFile,
          expectedSha256: expectedHash,
        ),
        throwsA(isA<IntegrityException>()),
      );
      expect(destFile.existsSync(), isFalse);
      expect(partFile.existsSync(), isFalse);
      await senderCh.close();
      await receiverCh.close();
    });
  });
}
