/// BulkImportProgressSheet — Progress bottom sheet for multi-file imports
library;

import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_mobile/core/models/import_progress.dart';
import 'package:flutter_mobile/core/providers.dart';
import 'package:flutter_mobile/core/theme/index.dart';
import 'package:flutter_mobile/features/albums/presentation/screens/fill_in_details_screen.dart';
import 'package:flutter_mobile/shared/widgets/clay_card.dart';

class BulkImportProgressSheet extends ConsumerStatefulWidget {
  const BulkImportProgressSheet({
    super.key,
    required this.albumId,
    required this.files,
  });

  final String albumId;
  final List<File> files;

  static Future<void> show(BuildContext context, {required String albumId, required List<File> files}) {
    return showModalBottomSheet<void>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BulkImportProgressSheet(albumId: albumId, files: files),
    );
  }

  @override
  ConsumerState<BulkImportProgressSheet> createState() => _BulkImportProgressSheetState();
}

class _BulkImportProgressSheetState extends ConsumerState<BulkImportProgressSheet> {
  StreamSubscription<ImportProgress>? _subscription;
  ImportProgress? _latestProgress;
  bool _isCancelled = false;
  bool _isFinished = false;

  @override
  void initState() {
    super.initState();
    _startImport();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  void _startImport() {
    final repo = ref.read(entryRepositoryProvider);
    _subscription = repo.importMany(albumId: widget.albumId, files: widget.files).listen(
      (progress) {
        if (!mounted) return;
        setState(() {
          _latestProgress = progress;
          if (progress.isDone) {
            _isFinished = true;
          }
        });
      },
      onError: (_) {
        if (!mounted) return;
        setState(() {
          _isFinished = true;
        });
      },
      onDone: () {
        if (!mounted) return;
        setState(() {
          _isFinished = true;
        });
      },
    );
  }

  void _cancel() {
    _subscription?.cancel();
    setState(() {
      _isCancelled = true;
      _isFinished = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.kiokuColors;
    final typography = Theme.of(context).textTheme;

    final progress = _latestProgress;
    final completed = progress?.completed ?? 0;
    final total = progress?.total ?? widget.files.length;
    final failed = progress?.failed ?? 0;
    final currentFileName = progress?.currentFileName ?? '';
    final percent = total > 0 ? (completed + failed) / total : 0.0;

    return Container(
      padding: const EdgeInsets.all(AppTheme.spacingLg),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.radiusCard)),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  _isFinished ? Icons.check_circle_outline : Icons.cloud_upload_outlined,
                  color: colors.primary,
                  size: 24,
                ),
                const SizedBox(width: 10),
                Text(
                  _isFinished
                      ? (_isCancelled ? 'Import Cancelled' : 'Import Complete')
                      : 'Importing to Diary...',
                  style: typography.headlineSmall?.copyWith(fontSize: 18, color: colors.ink),
                ),
              ],
            ),
            const SizedBox(height: AppTheme.spacingMd),

            LinearProgressIndicator(
              value: percent,
              backgroundColor: colors.surfaceContainerLow,
              color: colors.primary,
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
            ),
            const SizedBox(height: AppTheme.spacingSm),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _isFinished
                      ? 'Added $completed of $total'
                      : 'Importing $completed of $total...',
                  style: typography.bodyMedium?.copyWith(color: colors.ink),
                ),
                if (failed > 0)
                  Text(
                    '$failed failed',
                    style: typography.bodySmall?.copyWith(color: Colors.redAccent),
                  ),
              ],
            ),
            if (currentFileName.isNotEmpty && !_isFinished) ...[
              const SizedBox(height: 4),
              Text(
                currentFileName,
                style: typography.bodySmall?.copyWith(color: colors.inkMuted, fontSize: 11),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            const SizedBox(height: AppTheme.spacingLg),

            if (!_isFinished) ...[
              OutlinedButton(
                onPressed: _cancel,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppTheme.radiusCard),
                  ),
                  side: BorderSide(color: colors.divider),
                ),
                child: Text('Cancel', style: typography.bodyMedium?.copyWith(color: colors.ink)),
              ),
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppTheme.radiusCard),
                        ),
                        side: BorderSide(color: colors.divider),
                      ),
                      child: Text('Done', style: typography.bodyMedium?.copyWith(color: colors.ink)),
                    ),
                  ),
                  if (completed > 0) ...[
                    const SizedBox(width: AppTheme.spacingMd),
                    Expanded(
                      flex: 2,
                      child: ClayButton(
                        label: 'Fill in Details',
                        variant: ClayButtonVariant.primary,
                        icon: const Icon(Icons.edit_note, size: 18),
                        onPressed: () {
                          Navigator.of(context).pop();
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => FillInDetailsScreen(albumId: widget.albumId),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ],
            const SizedBox(height: AppTheme.spacingSm),
          ],
        ),
      ),
    );
  }
}
