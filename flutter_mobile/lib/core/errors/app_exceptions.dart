/// Typed domain exceptions for Kioku local-first & P2P operations.
library;

abstract class KiokuException implements Exception {
  final String message;
  final Object? cause;

  const KiokuException(this.message, [this.cause]);

  @override
  String toString() => '$runtimeType: $message';
}

class StorageException extends KiokuException {
  const StorageException(super.message, [super.cause]);
}

class IntegrityException extends KiokuException {
  const IntegrityException(super.message, [super.cause]);
}

class MediaNotFoundException extends KiokuException {
  const MediaNotFoundException(super.message, [super.cause]);
}

class VariantNotFoundException extends KiokuException {
  const VariantNotFoundException(super.message, [super.cause]);
}

class UnsupportedFormatException extends KiokuException {
  const UnsupportedFormatException(super.message, [super.cause]);
}

class PermissionDeniedException extends KiokuException {
  const PermissionDeniedException(super.message, [super.cause]);
}

class NetworkUnavailableException extends KiokuException {
  const NetworkUnavailableException(super.message, [super.cause]);
}

class PeerUnreachableException extends KiokuException {
  const PeerUnreachableException(super.message, [super.cause]);
}
