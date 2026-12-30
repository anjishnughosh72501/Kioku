/// StorageManagerScreen — Local app-private storage usage & download policies.
///
/// Displays real disk usage computed from `LocalStoragePaths` and Drift
/// metadata (no hardcoded demo numbers).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers.dart';
import '../../../../core/storage/local_storage_paths.dart';
import '../../../../core/theme/index.dart';
import '../../../../shared/widgets/clay_card.dart';
import '../../domain/models/download_models.dart';

class StorageManagerScreen extends ConsumerWidget {
  const StorageManagerScreen({super.key});

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    const units = ['KB', 'MB', 'GB', 'TB'];
    double value = bytes / 1024.0;
    int unitIndex = 0;
    while (value >= 1024.0 && unitIndex < units.length - 1) {
      value /= 1024.0;
      unitIndex++;
    }
    return '${value.toStringAsFixed(value >= 10 ? 1 : 2)} ${units[unitIndex]}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.kiokuColors;
    final breakdownAsync = ref.watch(storageBreakdownProvider);
    final prefsAsync = ref.watch(downloadPreferencesProvider('global'));

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        elevation: 0,
        title: Text(
          'Storage & Downloads',
          style: TextStyle(color: colors.ink, fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh storage',
            icon: Icon(Icons.refresh_rounded, color: colors.ink),
            onPressed: () {
              ref.invalidate(storageBreakdownProvider);
              ref.invalidate(downloadPreferencesProvider('global'));
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          breakdownAsync.when(
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ),
            ),
            error: (err, _) => ClayCard(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Could not calculate storage usage: $err',
                style: TextStyle(color: colors.danger),
              ),
            ),
            data: (breakdown) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClayCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Total App Storage',
                        style: TextStyle(
                          color: colors.inkMuted,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        formatBytes(breakdown.totalBytes),
                        style: TextStyle(
                          color: colors.ink,
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 16),
                      _StorageRow(label: 'Originals', bytes: breakdown.originalsBytes, colors: colors),
                      _StorageRow(label: 'Regular quality', bytes: breakdown.regularBytes, colors: colors),
                      _StorageRow(label: 'Low quality', bytes: breakdown.lowBytes, colors: colors),
                      _StorageRow(label: 'Thumbnails', bytes: breakdown.thumbsBytes, colors: colors),
                      _StorageRow(label: 'Legacy local diary', bytes: breakdown.legacyVaultBytes, colors: colors),
                      _StorageRow(label: 'Temporary transfers', bytes: breakdown.tempTransfersBytes, colors: colors),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                ClayCard(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Clean temporary transfers',
                              style: TextStyle(
                                color: colors.ink,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Removes incomplete download staging files only.',
                              style: TextStyle(color: colors.inkMuted, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          final paths = await LocalStoragePaths.resolve();
                          final removed = await paths.sweepTempTransfers();
                          ref.invalidate(storageBreakdownProvider);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  removed == 0
                                      ? 'No temporary transfer files to remove.'
                                      : 'Removed $removed temporary file(s).',
                                ),
                              ),
                            );
                          }
                        },
                        child: Text('Clean', style: TextStyle(color: colors.primary)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Download Preferences',
            style: TextStyle(
              color: colors.ink,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          prefsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => ClayCard(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Could not load download preferences: $err',
                style: TextStyle(color: colors.danger),
              ),
            ),
            data: (prefs) => ClayCard(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  for (final policy in DownloadQualityPolicy.values)
                    RadioListTile<DownloadQualityPolicy>(
                      value: policy,
                      groupValue: prefs.defaultQuality,
                      activeColor: colors.primary,
                      title: Text(policy.label, style: TextStyle(color: colors.ink)),
                      onChanged: (next) async {
                        if (next == null) return;
                        await ref.read(localMediaRepositoryProvider).saveDownloadPreferences(
                              prefs.copyWith(defaultQuality: next),
                            );
                        ref.invalidate(downloadPreferencesProvider('global'));
                      },
                    ),
                  Divider(color: colors.dividerLight, height: 1),
                  SwitchListTile(
                    value: prefs.autoDownloadLow,
                    activeColor: colors.primary,
                    title: Text('Auto-download low quality', style: TextStyle(color: colors.ink)),
                    subtitle: Text(
                      'Only when explicitly enabled; never silent on first install.',
                      style: TextStyle(color: colors.inkMuted, fontSize: 12),
                    ),
                    onChanged: (val) async {
                      await ref.read(localMediaRepositoryProvider).saveDownloadPreferences(
                            prefs.copyWith(autoDownloadLow: val),
                          );
                      ref.invalidate(downloadPreferencesProvider('global'));
                    },
                  ),
                  SwitchListTile(
                    value: prefs.wifiOnly,
                    activeColor: colors.primary,
                    title: Text('Download on Wi-Fi only', style: TextStyle(color: colors.ink)),
                    subtitle: Text(
                      'Protects mobile data during peer-to-peer transfers.',
                      style: TextStyle(color: colors.inkMuted, fontSize: 12),
                    ),
                    onChanged: (val) async {
                      await ref.read(localMediaRepositoryProvider).saveDownloadPreferences(
                            prefs.copyWith(wifiOnly: val),
                          );
                      ref.invalidate(downloadPreferencesProvider('global'));
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StorageRow extends StatelessWidget {
  const _StorageRow({
    required this.label,
    required this.bytes,
    required this.colors,
  });

  final String label;
  final int bytes;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: colors.inkMuted, fontSize: 13)),
          Text(
            StorageManagerScreen.formatBytes(bytes),
            style: TextStyle(
              color: colors.ink,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
