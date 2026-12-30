/// Transport-agnostic WebRTC / P2P connection and DataChannel interfaces.
///
/// Allows unit tests to use loopback channels and future releases to swap
/// transports or enable optional TURN relay servers without changing callers.
library;

import 'dart:async';
import 'dart:typed_data';

class IceServerConfig {
  final List<String> urls;
  final String? username;
  final String? credential;

  const IceServerConfig({
    required this.urls,
    this.username,
    this.credential,
  });

  bool get isTurn => urls.any((u) => u.startsWith('turn:') || u.startsWith('turns:'));

  Map<String, dynamic> toRtcConfig() => {
        'urls': urls,
        if (username != null) 'username': username,
        if (credential != null) 'credential': credential,
      };
}

class PeerChannelMessage {
  final String? text;
  final Uint8List? binary;

  const PeerChannelMessage.text(String this.text) : binary = null;
  const PeerChannelMessage.binary(Uint8List this.binary) : text = null;

  bool get isBinary => binary != null;
}

abstract interface class PeerDataChannel {
  Stream<PeerChannelMessage> get messages;
  int get bufferedAmount;
  bool get isOpen;

  Future<void> sendText(String text);
  Future<void> sendBinary(Uint8List data);
  Future<void> waitForDrain(int lowWaterMarkBytes);
  Future<void> close();
}

abstract interface class PeerConnectionService {
  Future<PeerDataChannel> connectToPeer({
    required String roomId,
    required String targetUserId,
    required String targetDeviceId,
    Duration timeout = const Duration(seconds: 20),
  });

  Future<void> disconnect(String targetDeviceId);
  Future<void> dispose();
}
