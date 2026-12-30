/// Authenticated WebSocket signalling client for Cloudflare Durable Object rooms.
///
/// Relays SDP offers/answers, ICE candidates, and presence events ONLY.
/// Never transmits media bytes over this socket.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../../core/errors/app_exceptions.dart';
import '../../../core/networking/kioku_api_config.dart';

class SignallingEvent {
  final String type;
  final String? fromUserId;
  final String? fromDeviceId;
  final Object? payload;
  final List<Map<String, dynamic>>? peers;
  final String? errorCode;
  final String? errorReason;

  const SignallingEvent({
    required this.type,
    this.fromUserId,
    this.fromDeviceId,
    this.payload,
    this.peers,
    this.errorCode,
    this.errorReason,
  });

  factory SignallingEvent.fromJson(Map<String, dynamic> json) {
    final rawPeers = json['peers'] as List<dynamic>?;
    return SignallingEvent(
      type: (json['type'] as String?) ?? 'unknown',
      fromUserId: json['fromUserId'] as String?,
      fromDeviceId: json['fromDeviceId'] as String?,
      payload: json['payload'],
      peers: rawPeers?.map((e) => Map<String, dynamic>.from(e as Map)).toList(),
      errorCode: json['code'] as String?,
      errorReason: json['reason'] as String?,
    );
  }
}

class SignallingClient {
  static const int maxMessageBytes = 64 * 1024;

  WebSocket? _socket;
  final StreamController<SignallingEvent> _events =
      StreamController<SignallingEvent>.broadcast();

  Stream<SignallingEvent> get events => _events.stream;
  bool get isConnected => _socket != null && _socket!.readyState == WebSocket.open;

  Future<void> connect({
    required String roomId,
    required String sessionToken,
  }) async {
    if (!KiokuApiConfig.isConfigured) {
      throw const NetworkUnavailableException(
        'Signalling server URL (KIOKU_API_URL) is not configured.',
      );
    }

    final httpUri = KiokuApiConfig.endpoint('/v1/signalling/ws', {'room': roomId});
    final wsScheme = httpUri.scheme == 'https' ? 'wss' : 'ws';
    final wsUri = httpUri.replace(scheme: wsScheme);

    try {
      final socket = await WebSocket.connect(
        wsUri.toString(),
        headers: {'Authorization': 'Bearer $sessionToken'},
      );
      _socket = socket;
      socket.listen(
        (raw) {
          if (raw is! String) return;
          try {
            final decoded = jsonDecode(raw) as Map<String, dynamic>;
            if (!_events.isClosed) {
              _events.add(SignallingEvent.fromJson(decoded));
            }
          } catch (_) {}
        },
        onError: (Object err, StackTrace st) {
          if (!_events.isClosed) {
            _events.addError(
              NetworkUnavailableException('Signalling connection error.', err),
              st,
            );
          }
        },
        onDone: () {
          _socket = null;
        },
      );
    } on SocketException catch (e) {
      throw NetworkUnavailableException('Could not reach signalling server.', e);
    } on WebSocketException catch (e) {
      throw NetworkUnavailableException('WebSocket signalling handshake failed.', e);
    }
  }

  void sendSignal({
    required String type,
    required String targetDeviceId,
    required Map<String, dynamic> payload,
  }) {
    final socket = _socket;
    if (socket == null || socket.readyState != WebSocket.open) {
      throw const PeerUnreachableException('Signalling channel is not connected.');
    }
    final encoded = jsonEncode({
      'type': type,
      'targetDeviceId': targetDeviceId,
      'payload': payload,
    });
    if (utf8.encode(encoded).length > maxMessageBytes) {
      throw ArgumentError('Signalling message exceeds 64 KB limit.');
    }
    socket.add(encoded);
  }

  void ping() {
    final socket = _socket;
    if (socket != null && socket.readyState == WebSocket.open) {
      socket.add(jsonEncode({'type': 'ping'}));
    }
  }

  Future<void> disconnect() async {
    final socket = _socket;
    _socket = null;
    if (socket != null) {
      await socket.close(WebSocketStatus.normalClosure);
    }
  }

  Future<void> dispose() async {
    await disconnect();
    await _events.close();
  }
}
