/// Kioku App Entry Point
/// Initializes services, sets up providers, and runs the app
library;

import 'dart:async';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:flutter_mobile/core/crypto/key_store.dart';
import 'package:flutter_mobile/core/theme/index.dart';
import 'package:flutter_mobile/app_router.dart';
import 'package:flutter_mobile/core/services/app_lock_service.dart';
import 'package:flutter_mobile/core/services/backup_service.dart';
import 'package:flutter_mobile/core/services/error_reporter.dart';
import 'package:flutter_mobile/core/services/local_settings_service.dart';
import 'package:flutter_mobile/core/services/temp_cache_service.dart';
import 'package:flutter_mobile/core/storage/local_storage_paths.dart';
import 'package:flutter_mobile/features/auth/presentation/screens/app_lock_screen.dart';
import 'package:flutter_mobile/features/media_viewer/presentation/screens/video_player_screen.dart';

void main() async {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;

    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      ErrorReporter.instance.recordError(
        details.exceptionAsString(),
        details.stack,
        context: 'FlutterError',
      );
      if (kDebugMode) {
        debugPrint('Kioku FlutterError: ${details.exceptionAsString()}');
      }
    };

    PlatformDispatcher.instance.onError = (error, stack) {
      ErrorReporter.instance.recordError(error, stack, context: 'PlatformDispatcher');
      if (kDebugMode) {
        debugPrint('Kioku PlatformDispatcher Unhandled Error: $error\n$stack');
      }
      return true;
    };

    await TempCacheService.clearCacheAtStartup();
    await VideoPlayerScreen.sweepStaleTempVideos();
    await BackupService.sweepStaleRestoreStagingAtDefaultRoot();
    try {
      final storagePaths = await LocalStoragePaths.resolve();
      await storagePaths.sweepTempTransfers();
    } catch (_) {
      // Non-fatal: app storage directories will be initialized on first repository use.
    }
    AppLockService.instance.onLock = VideoPlayerScreen.sweepStaleTempVideos;
    await AppLockService.instance.init();
    try {
      await KeyStore.instance.initialize();
    } catch (_) {
      // If vault recovery is required, app launches and router/recovery flow can handle it
    }

    runApp(
      const ProviderScope(
        child: KiokuApp(),
      ),
    );
  }, (error, stack) {
    ErrorReporter.instance.recordError(error, stack, context: 'runZonedGuarded');
    if (kDebugMode) {
      debugPrint('Kioku runZonedGuarded Uncaught Zone Error: $error\n$stack');
    }
  });
}

/// Main app widget with theming and routing
class KiokuApp extends ConsumerWidget {
  const KiokuApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      restorationScopeId: 'kioku_app',
      title: 'Kioku 記憶',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.coffeeLight(),
      darkTheme: AppTheme.forestDark(),
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) {
        final mediaQuery = MediaQuery.of(context);
        return AppLockGate(
          child: MediaQuery(
            data: mediaQuery.copyWith(
              textScaler: mediaQuery.textScaler.clamp(
                minScaleFactor: 0.85,
                maxScaleFactor: 2.5,
              ),
            ),
            child: child!,
          ),
        );
      },
    );
  }
}

/// Theme mode provider (persisted)
final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>((ref) {
  return ThemeModeNotifier();
});

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier() : super(ThemeMode.system) {
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final settings = LocalSettingsService.instance;
    final modeStr = await settings.getString('theme_mode_pref');
    if (modeStr == 'light') {
      state = ThemeMode.light;
    } else if (modeStr == 'dark') {
      state = ThemeMode.dark;
    } else if (modeStr == 'system') {
      state = ThemeMode.system;
    } else if (await settings.containsKey('theme_dark')) {
      final isDark = await settings.getBool('theme_dark') ?? true;
      state = isDark ? ThemeMode.dark : ThemeMode.light;
    } else {
      state = ThemeMode.system;
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    final settings = LocalSettingsService.instance;
    await settings.setString('theme_mode_pref', mode.name);
    await settings.setBool('theme_dark', mode == ThemeMode.dark);
  }

  Future<void> toggleTheme() async {
    final next = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    await setThemeMode(next);
  }
}
