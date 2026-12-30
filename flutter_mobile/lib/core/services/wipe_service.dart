import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../crypto/key_store.dart';
import '../database/database.dart';
import 'app_lock_service.dart';
import 'error_reporter.dart';
import 'temp_cache_service.dart';

/// Permanently erases all local diary data, encrypted vault files, database rows,
/// temp caches, app lock state, and secure storage keys.
class WipeService {
  WipeService._();

  static Future<void> deleteAllData({
    required AppDatabase database,
    KeyStore? keyStore,
    AppLockService? lockService,
    Directory? customRootDir,
    Directory? customCacheDir,
  }) async {
    final ks = keyStore ?? KeyStore.instance;
    final lock = lockService ?? AppLockService.instance;

    // 1. Wipe database tables (v1/v2 + v3 local-first/P2P tables)
    await database.transaction(() async {
      await database.delete(database.entries).go();
      await database.delete(database.albums).go();
      await database.delete(database.appSettings).go();
      await database.clearV3Tables();
    });

    // 2. Wipe vault and any staging/legacy directories under Kioku/
    final Directory kiokuDir;
    if (customRootDir != null) {
      kiokuDir = customRootDir;
    } else {
      final docs = await getApplicationDocumentsDirectory();
      kiokuDir = Directory(p.join(docs.path, 'Kioku'));
    }

    if (await kiokuDir.exists()) {
      await for (final entity in kiokuDir.list(followLinks: false)) {
        final name = p.basename(entity.path);
        // Keep diary.db file itself intact (tables already cleared above) so open Drift connection stays valid.
        if (name.startsWith('diary.db')) continue;
        try {
          await entity.delete(recursive: true);
        } catch (_) {}
      }
    }

    // 3. Clear temporary media & video caches
    await TempCacheService.clearCacheAtStartup(cacheDirOverride: customCacheDir);

    // 4. Wipe lock state, error logs, and cryptographic keys
    await lock.wipeAll();
    await ks.wipeAll();
    ErrorReporter.instance.clearLogs();
  }
}
