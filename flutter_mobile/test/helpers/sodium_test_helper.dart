import 'dart:ffi';
import 'dart:io';

// ignore_for_file: depend_on_referenced_packages, implementation_imports
import 'package:sodium/sodium.dart';
import 'package:sodium/sodium_sumo.dart';
import 'package:sodium_libs/src/sodium_platform.dart';

/// Cross-platform [SodiumPlatform] for `flutter test` on Linux, macOS, and Windows.
class TestSodiumPlatform extends SodiumPlatform {
  static bool _registered = false;

  static void registerWith() {
    if (_registered) return;
    SodiumPlatform.instance = TestSodiumPlatform();
    _registered = true;
  }

  static DynamicLibrary _openLibsodium() {
    final List<String> candidates;
    if (Platform.isWindows) {
      candidates = ['libsodium.dll'];
    } else if (Platform.isMacOS) {
      candidates = [
        'libsodium.dylib',
        '/opt/homebrew/lib/libsodium.dylib',
        '/usr/local/lib/libsodium.dylib',
      ];
    } else if (Platform.isLinux) {
      candidates = [
        'libsodium.so.23',
        'libsodium.so',
        '/usr/lib/x86_64-linux-gnu/libsodium.so.23',
        '/usr/lib/aarch64-linux-gnu/libsodium.so.23',
      ];
    } else {
      throw UnsupportedError(
        'Unsupported test host OS: ${Platform.operatingSystem}',
      );
    }

    Object? lastError;
    for (final path in candidates) {
      try {
        return DynamicLibrary.open(path);
      } catch (e) {
        lastError = e;
      }
    }
    throw StateError(
      'Could not load libsodium on ${Platform.operatingSystem}. '
      'Tried: ${candidates.join(', ')}. Last error: $lastError',
    );
  }

  @override
  Future<Sodium> loadSodium() => SodiumInit.init2(_openLibsodium);

  @override
  Future<SodiumSumo> loadSodiumSumo() => SodiumSumoInit.init2(_openLibsodium);
}
