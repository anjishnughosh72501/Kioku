/// Cross-platform test helper for libsodium initialization.
/// With `sodium` 4.x Native Assets, `SodiumSumoInit.init()` loads libsodium
/// automatically on Linux, macOS, and Windows without manual `DynamicLibrary` loading.
class TestSodiumPlatform {
  static void registerWith() {}
}
