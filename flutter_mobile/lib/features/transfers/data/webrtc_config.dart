/// Default WebRTC ICE configuration for Kioku MVP.
///
/// MVP uses STUN only (no paid TURN relay deployed).
/// Symmetric NAT / strict carrier firewalls may prevent direct P2P connections;
/// callers must surface clear retry/relay-required guidance when ICE fails.
library;

import '../domain/services/peer_connection_service.dart';

class WebRtcConfig {
  WebRtcConfig._();

  static const String dataChannelLabel = 'kioku-transfer';
  static const int defaultChunkSizeBytes = 32 * 1024; // 32 KB
  static const int backpressureHighWaterBytes = 256 * 1024; // 256 KB
  static const int backpressureLowWaterBytes = 64 * 1024; // 64 KB
  static const Duration connectionTimeout = Duration(seconds: 20);

  static const List<IceServerConfig> mvpIceServers = [
    IceServerConfig(urls: ['stun:stun.l.google.com:19302']),
    IceServerConfig(urls: ['stun:stun1.l.google.com:19302']),
  ];

  /// Honest user-facing diagnostic when a direct STUN connection fails.
  static const String directConnectionFailureMessage =
      'The peer could not be reached directly. Retrying may work, '
      'but some mobile networks require a relay service.';
}
