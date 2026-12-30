/// ProfileScreen — Diary settings, theme, local identity, app lock, and legal info.
library;

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;

import 'package:flutter_mobile/core/crypto/key_store.dart';
import 'package:flutter_mobile/core/crypto/recovery_service.dart';
import 'package:flutter_mobile/core/providers.dart';
import 'package:flutter_mobile/core/services/app_lock_service.dart';
import 'package:flutter_mobile/core/services/backup_service.dart';
import 'package:flutter_mobile/core/services/wipe_service.dart';
import 'package:flutter_mobile/core/services/error_reporter.dart';
import 'package:flutter_mobile/core/services/local_settings_service.dart';
import 'package:flutter_mobile/core/theme/index.dart';
import 'package:flutter_mobile/features/auth/presentation/widgets/username_dialog.dart';
import 'package:flutter_mobile/main.dart';
import 'package:flutter_mobile/shared/widgets/clay_card.dart';
import 'package:flutter_mobile/shared/widgets/create_album_dialog.dart';
import 'package:flutter_mobile/shared/widgets/washi_tape.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  String _username = 'Storyteller';

  @override
  void initState() {
    super.initState();
    _loadUsername();
  }

  Future<void> _loadUsername() async {
    final name = await LocalSettingsService.instance.getString(UsernameDialog.prefKey);
    if (mounted && name != null && name.trim().isNotEmpty) {
      setState(() => _username = name.trim());
    }
  }

  void _showSetPinDialog(BuildContext context, AppColors colors) {
    final pinController = TextEditingController();
    final confirmController = TextEditingController();
    String? error;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: colors.surfaceContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusCard)),
          title: Text('Set 4 to 6-digit PIN', style: TextStyle(color: colors.ink)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: pinController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Enter PIN'),
              ),
              TextField(
                controller: confirmController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Confirm PIN'),
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text('Cancel', style: TextStyle(color: colors.inkMuted)),
            ),
            ClayButton(
              label: 'Save PIN',
              variant: ClayButtonVariant.primary,
              onPressed: () async {
                final p1 = pinController.text.trim();
                final p2 = confirmController.text.trim();
                if (p1.length < 4) {
                  setDialogState(() => error = 'PIN must be 4 to 6 digits');
                  return;
                }
                if (p1 != p2) {
                  setDialogState(() => error = 'PINs do not match');
                  return;
                }
                await AppLockService.instance.setPin(p1);
                if (mounted) setState(() {});
                if (dialogCtx.mounted) Navigator.pop(dialogCtx);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showDisablePinDialog(BuildContext context, AppColors colors) {
    final pinController = TextEditingController();
    String? error;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: colors.surfaceContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusCard)),
          title: Text('Confirm PIN to Disable', style: TextStyle(color: colors.ink)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: pinController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Current PIN'),
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text('Cancel', style: TextStyle(color: colors.inkMuted)),
            ),
            ClayButton(
              label: 'Disable',
              variant: ClayButtonVariant.primary,
              onPressed: () async {
                final ok = await AppLockService.instance.disableLock(pinController.text.trim());
                if (ok) {
                  if (mounted) setState(() {});
                  if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                } else {
                  setDialogState(() => error = 'Incorrect PIN');
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<String?> _promptRecoveryPhraseDialog(
    BuildContext context,
    AppColors colors, {
    required String title,
    required String description,
  }) async {
    final controller = TextEditingController();
    String? error;
    return showDialog<String>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: colors.surfaceContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusCard)),
          title: Text(title, style: TextStyle(color: colors.ink)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(description, style: TextStyle(color: colors.inkMuted, fontSize: 13)),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                maxLines: 3,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  labelText: '24-word recovery phrase',
                  hintText: 'word1 word2 ... word24',
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text('Cancel', style: TextStyle(color: colors.inkMuted)),
            ),
            ClayButton(
              label: 'Continue',
              variant: ClayButtonVariant.primary,
              onPressed: () {
                final phrase = controller.text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
                if (!RecoveryService.instance.validatePhrase(phrase)) {
                  setDialogState(() => error = 'Enter a valid 24-word BIP-39 recovery phrase.');
                  return;
                }
                Navigator.pop(dialogCtx, phrase);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleExportBackup(BuildContext context, AppColors colors) async {
    String? phrase = await KeyStore.instance.getRecoveryPhrase();
    if (phrase == null || !RecoveryService.instance.validatePhrase(phrase)) {
      if (!context.mounted) return;
      phrase = await _promptRecoveryPhraseDialog(
        context,
        colors,
        title: 'Encrypt Backup',
        description: 'Enter your 24-word recovery phrase to encrypt the backup.',
      );
      if (phrase == null) return;
    }

    final dirPath = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Choose backup destination folder',
    );
    if (dirPath == null || !context.mounted) return;

    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
    final destFile = File(p.join(dirPath, 'kioku-backup-$stamp.kiokubak'));
    final cancelToken = BackupCancelToken();
    final progressNotifier = ValueNotifier<BackupProgress>(
      const BackupProgress(
        stage: 'preparing',
        completedItems: 0,
        totalItems: 0,
        bytesProcessed: 0,
        totalBytes: 0,
      ),
    );

    if (!context.mounted) return;
    _showProgressDialog(context, colors, 'Exporting Backup', progressNotifier, cancelToken);

    try {
      final result = await ref.read(backupServiceProvider).exportBackup(
            destinationFile: destFile,
            recoveryPhrase: phrase,
            cancelToken: cancelToken,
            onProgress: (p) => progressNotifier.value = p,
          );
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Backup exported (${result.albumCount} albums, ${result.entryCount} entries).',
          ),
        ),
      );
    } on BackupCancelledException {
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Backup export cancelled.')),
      );
    } catch (e) {
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Backup export failed. Please check available storage.')),
      );
    } finally {
      progressNotifier.dispose();
    }
  }

  Future<void> _handleRestoreBackup(BuildContext context, AppColors colors) async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.any,
      dialogTitle: 'Select Kioku backup file',
    );
    final path = picked?.files.single.path;
    if (path == null || !context.mounted) return;

    final phrase = await _promptRecoveryPhraseDialog(
      context,
      colors,
      title: 'Restore From Backup',
      description:
          'Enter the 24-word recovery phrase used to create this backup. The archive will be fully verified before any local data is replaced.',
    );
    if (phrase == null || !context.mounted) return;

    final cancelToken = BackupCancelToken();
    final progressNotifier = ValueNotifier<BackupProgress>(
      const BackupProgress(
        stage: 'restoring',
        completedItems: 0,
        totalItems: 0,
        bytesProcessed: 0,
        totalBytes: 0,
      ),
    );

    _showProgressDialog(context, colors, 'Restoring Backup', progressNotifier, cancelToken);

    try {
      final result = await ref.read(backupServiceProvider).restoreBackup(
            backupFile: File(path),
            recoveryPhrase: phrase,
            cancelToken: cancelToken,
            onProgress: (p) => progressNotifier.value = p,
          );
      ref.invalidate(albumsProvider);
      ref.invalidate(diaryEntriesProvider);
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Restored ${result.albumCount} albums and ${result.entryCount} entries.',
          ),
        ),
      );
    } on BackupCancelledException {
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Restore cancelled. Existing data was not changed.')),
      );
    } on BackupAuthException {
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Incorrect recovery phrase for this backup. Existing data was not changed.'),
        ),
      );
    } on BackupFormatException {
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Backup file is invalid or corrupted. Existing data was not changed.'),
        ),
      );
    } catch (_) {
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Restore failed. Existing data was not changed.'),
        ),
      );
    } finally {
      progressNotifier.dispose();
    }
  }

  void _showProgressDialog(
    BuildContext context,
    AppColors colors,
    String title,
    ValueNotifier<BackupProgress> progressNotifier,
    BackupCancelToken cancelToken,
  ) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => PopScope(
        canPop: false,
        child: AlertDialog(
          backgroundColor: colors.surfaceContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusCard)),
          title: Text(title, style: TextStyle(color: colors.ink)),
          content: ValueListenableBuilder<BackupProgress>(
            valueListenable: progressNotifier,
            builder: (_, progress, __) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(
                  value: progress.totalItems > 0 ? progress.fraction : null,
                ),
                const SizedBox(height: 12),
                Text(
                  progress.totalItems > 0
                      ? '${progress.stage}: ${progress.completedItems} / ${progress.totalItems} files'
                      : '${progress.stage}...',
                  style: TextStyle(color: colors.inkMuted, fontSize: 13),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: cancelToken.cancel,
              child: Text('Cancel', style: TextStyle(color: colors.inkMuted)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleDeleteAllData(BuildContext context, AppColors colors) async {
    final lockService = AppLockService.instance;
    final pinController = TextEditingController();
    String? error;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: colors.surfaceContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusCard)),
          title: Text('Delete All Data?', style: TextStyle(color: colors.danger)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'This permanently erases all albums, photos, videos, encryption keys, and settings from this device. This cannot be undone unless you exported an encrypted backup.',
                style: TextStyle(color: colors.ink, fontSize: 13, height: 1.4),
              ),
              if (lockService.isEnabled) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: pinController,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Enter PIN to confirm'),
                ),
              ],
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: Text('Cancel', style: TextStyle(color: colors.inkMuted)),
            ),
            TextButton(
              onPressed: () async {
                if (lockService.isEnabled) {
                  final ok = await lockService.verifyPin(pinController.text.trim());
                  if (!ok) {
                    setDialogState(() => error = 'Incorrect PIN');
                    return;
                  }
                }
                if (dialogCtx.mounted) Navigator.pop(dialogCtx, true);
              },
              child: Text(
                'Delete Everything',
                style: TextStyle(color: colors.danger, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
    pinController.dispose();
    if (confirmed != true || !context.mounted) return;

    await WipeService.deleteAllData(database: ref.read(databaseProvider));
    ref.invalidate(albumsProvider);
    ref.invalidate(diaryEntriesProvider);
    if (context.mounted) {
      context.go('/onboarding');
    }
  }

  void _showTermsDialog(BuildContext context) {
    final colors = context.kiokuColors;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surfaceContainer,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusCard)),
        title: Text('Privacy & Terms', style: TextStyle(color: colors.ink)),
        content: const SingleChildScrollView(
          child: Text(
            'Kioku is a private, local-first personal diary.\n\n'
            '• All entries, photos, and stories are stored exclusively on your device.\n'
            '• Data is sealed with on-device encryption.\n'
            '• No accounts, network calls, remote servers, or background trackers exist.\n'
            '• You own 100% of your diary and data.',
            style: TextStyle(height: 1.5),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showErrorLogsModal(BuildContext context, AppColors colors, TextTheme typography) {
    final logs = ErrorReporter.instance.logs;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        height: MediaQuery.of(sheetCtx).size.height * 0.7,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Theme.of(sheetCtx).scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.shield_outlined, size: 20, color: colors.primary),
                const SizedBox(width: 8),
                Text(
                  'Privacy-Scrubbed Error Logs',
                  style: typography.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(sheetCtx),
                ),
              ],
            ),
            Text(
              'Zero analytics or tracking. All paths and identifiers are scrubbed locally.',
              style: typography.bodySmall?.copyWith(color: colors.inkMuted),
            ),
            const Divider(height: 24),
            Expanded(
              child: logs.isEmpty
                  ? const Center(child: Text('No errors recorded. Kioku is running cleanly!'))
                  : ListView.builder(
                      itemCount: logs.length,
                      itemBuilder: (ctx, i) {
                        final entry = logs[i];
                        return Card(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  entry.timestamp.toIso8601String().substring(11, 19),
                                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                                ),
                                const SizedBox(height: 4),
                                SelectableText(
                                  entry.message,
                                  style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: logs.isEmpty
                        ? null
                        : () {
                            final allText = logs
                                .map((l) => '${l.timestamp.toIso8601String()}: ${l.message}')
                                .join('\n');
                            Clipboard.setData(ClipboardData(text: allText));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Scrubbed logs copied to clipboard')),
                            );
                          },
                    icon: const Icon(Icons.copy, size: 16),
                    label: const Text('Copy All'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  onPressed: () {
                    ErrorReporter.instance.clearLogs();
                    Navigator.pop(sheetCtx);
                  },
                  tooltip: 'Clear logs',
                  icon: const Icon(Icons.delete_outline, size: 18),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.kiokuColors;
    final typography = Theme.of(context).textTheme;
    final themeMode = ref.watch(themeModeProvider);
    final lockService = AppLockService.instance;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppTheme.spacingLg),
          children: [
            const WashiTape(),
            const SizedBox(height: AppTheme.spacingMd),
            Text(
              'Settings',
              style: typography.headlineMedium?.copyWith(
                color: colors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppTheme.spacingLg),

            // About You Row
            ClayCard(
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.person_rounded, color: colors.primary, size: 24),
                  ),
                  const SizedBox(width: AppTheme.spacingMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'About You',
                          style: typography.bodySmall?.copyWith(color: colors.inkMuted),
                        ),
                        Text(
                          _username,
                          style: typography.titleMedium?.copyWith(
                            color: colors.ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.edit_outlined, color: colors.primary),
                    tooltip: 'Edit Name',
                    onPressed: () async {
                      await UsernameDialog.showEdit(context);
                      await _loadUsername();
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppTheme.spacingMd),

            // Theme Card
            ClayCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.palette_outlined, size: 20, color: colors.primary),
                      const SizedBox(width: AppTheme.spacingSm),
                      Text(
                        'Appearance',
                        style: typography.titleSmall?.copyWith(
                          color: colors.ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTheme.spacingMd),
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.light,
                        label: Text('Light'),
                        icon: Icon(Icons.light_mode_outlined),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        label: Text('Dark'),
                        icon: Icon(Icons.dark_mode_outlined),
                      ),
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text('System'),
                        icon: Icon(Icons.brightness_auto_outlined),
                      ),
                    ],
                    selected: {themeMode},
                    onSelectionChanged: (Set<ThemeMode> newSelection) {
                      ref.read(themeModeProvider.notifier).setThemeMode(newSelection.first);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppTheme.spacingMd),

            // Security & App Lock Card
            ClayCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.lock_outline_rounded, size: 20, color: colors.primary),
                      const SizedBox(width: AppTheme.spacingSm),
                      Text(
                        'Security & Vault',
                        style: typography.titleSmall?.copyWith(
                          color: colors.ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTheme.spacingMd),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('App Lock (PIN)', style: TextStyle(color: colors.ink)),
                    subtitle: Text(
                      lockService.isEnabled
                          ? 'PIN protection is active (locks UI; keep an OS screen lock too)'
                          : 'Protect your diary UI with a PIN',
                      style: TextStyle(color: colors.inkMuted, fontSize: 12),
                    ),
                    value: lockService.isEnabled,
                    onChanged: (val) {
                      if (val) {
                        _showSetPinDialog(context, colors);
                      } else {
                        _showDisablePinDialog(context, colors);
                      }
                    },
                  ),
                  if (lockService.isEnabled) ...[
                    const Divider(),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Biometric Unlock', style: TextStyle(color: colors.ink)),
                      subtitle: Text(
                        'Allow Face ID / Touch ID / fingerprint to unlock',
                        style: TextStyle(color: colors.inkMuted, fontSize: 12),
                      ),
                      value: lockService.biometricEnabled,
                      onChanged: (val) async {
                        if (val) {
                          final supported = await lockService.canUseBiometrics();
                          if (!supported) {
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Biometrics are not available on this device.'),
                              ),
                            );
                            return;
                          }
                        }
                        await lockService.setBiometricEnabled(val);
                        if (mounted) setState(() {});
                      },
                    ),
                  ],
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.key_rounded, color: colors.primary),
                    title: Text('Recovery Phrase', style: TextStyle(color: colors.ink)),
                    subtitle: Text(
                      'View 24-word recovery phrase for your encrypted vault',
                      style: TextStyle(color: colors.inkMuted, fontSize: 12),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push('/recovery-reveal'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppTheme.spacingMd),

            // Libraries Card
            ClayCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: Icon(Icons.folder_shared_outlined, color: colors.primary),
                title: Text('Shared Libraries', style: TextStyle(color: colors.ink)),
                subtitle: Text(
                  'Create and manage personal and shared photo libraries',
                  style: TextStyle(color: colors.inkMuted, fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/libraries'),
              ),
            ),
            const SizedBox(height: AppTheme.spacingMd),

            // Friends Card
            ClayCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: Icon(Icons.group_outlined, color: colors.primary),
                title: Text('Friends', style: TextStyle(color: colors.ink)),
                subtitle: Text(
                  'Connect with friends using friend codes and invitations',
                  style: TextStyle(color: colors.inkMuted, fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/friends'),
              ),
            ),
            const SizedBox(height: AppTheme.spacingMd),

            // Downloads Card
            ClayCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: Icon(Icons.swap_vert_rounded, color: colors.primary),
                title: Text('Downloads & Transfers', style: TextStyle(color: colors.ink)),
                subtitle: Text(
                  'Track active, queued, and completed peer-to-peer transfers',
                  style: TextStyle(color: colors.inkMuted, fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/downloads'),
              ),
            ),
            const SizedBox(height: AppTheme.spacingMd),

            // Storage & Downloads Card
            ClayCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: Icon(Icons.storage_rounded, color: colors.primary),
                title: Text('Storage & Downloads', style: TextStyle(color: colors.ink)),
                subtitle: Text(
                  'View app storage usage and download quality preferences',
                  style: TextStyle(color: colors.inkMuted, fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/storage'),
              ),
            ),
            const SizedBox(height: AppTheme.spacingMd),

            // Backup & Restore Card
            ClayCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.backup_outlined, size: 20, color: colors.primary),
                      const SizedBox(width: AppTheme.spacingSm),
                      Text(
                        'Backup & Restore',
                        style: typography.titleSmall?.copyWith(
                          color: colors.ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTheme.spacingSm),
                  Text(
                    'Backups are streamed into a single encrypted file keyed by your 24-word recovery phrase.',
                    style: typography.bodySmall?.copyWith(color: colors.inkMuted),
                  ),
                  const SizedBox(height: AppTheme.spacingMd),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.upload_file_rounded, color: colors.primary),
                    title: Text('Export Encrypted Backup', style: TextStyle(color: colors.ink)),
                    subtitle: Text(
                      'Save all albums, entries, and media to a folder',
                      style: TextStyle(color: colors.inkMuted, fontSize: 12),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _handleExportBackup(context, colors),
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.download_for_offline_outlined, color: colors.primary),
                    title: Text('Restore From Backup', style: TextStyle(color: colors.ink)),
                    subtitle: Text(
                      'Verify and restore a .kiokubak file with your recovery phrase',
                      style: TextStyle(color: colors.inkMuted, fontSize: 12),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _handleRestoreBackup(context, colors),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppTheme.spacingMd),

            // Albums Card
            ClayCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.photo_library_outlined, size: 20, color: colors.primary),
                      const SizedBox(width: AppTheme.spacingSm),
                      Text(
                        'Albums',
                        style: typography.titleSmall?.copyWith(
                          color: colors.ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTheme.spacingMd),
                  ClayButton(
                    label: 'Create New Album',
                    icon: const Icon(Icons.add_rounded, size: 18),
                    onPressed: () => CreateAlbumDialog.show(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppTheme.spacingMd),

            // About & Diagnostics Card
            ClayCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline_rounded, size: 20, color: colors.primary),
                      const SizedBox(width: AppTheme.spacingSm),
                      Text(
                        'About & Privacy',
                        style: typography.titleSmall?.copyWith(
                          color: colors.ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTheme.spacingSm),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Privacy Policy & Terms', style: TextStyle(color: colors.ink)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _showTermsDialog(context),
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Privacy-Scrubbed Error Logs', style: TextStyle(color: colors.ink)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _showErrorLogsModal(context, colors, typography),
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.delete_forever_outlined, color: colors.danger),
                    title: Text(
                      'Delete All Data',
                      style: TextStyle(color: colors.danger, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      'Permanently erase all entries, albums, keys, and settings',
                      style: TextStyle(color: colors.inkMuted, fontSize: 12),
                    ),
                    onTap: () => _handleDeleteAllData(context, colors),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 80),
          ],
        ),
      ),
    );
  }
}
