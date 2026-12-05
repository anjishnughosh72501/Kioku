/// MemoryCard — Renders a diary entry in the feed or album view
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import 'package:flutter_mobile/core/models/diary_entry.dart';
import 'package:flutter_mobile/core/providers.dart';
import 'package:flutter_mobile/core/theme/index.dart';
import 'package:flutter_mobile/shared/widgets/clay_card.dart';
import 'package:flutter_mobile/shared/widgets/diary_thumb.dart';
import 'package:flutter_mobile/shared/design_system/encrypted_badge.dart';

class MemoryCard extends ConsumerWidget {
  const MemoryCard({
    super.key,
    required this.item,
    required this.colors,
    required this.typography,
    this.albumName,
  });

  final DiaryEntry item;
  final AppColors colors;
  final TextTheme typography;
  final String? albumName;

  void _showContextMenu(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.radiusCard)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: colors.divider,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            ListTile(
              leading: Icon(Icons.share_outlined, color: colors.ink),
              title: Text('Share headline', style: typography.bodyMedium?.copyWith(color: colors.ink)),
              onTap: () {
                Navigator.of(ctx).pop();
                final text = item.caption ?? (item.hasStory ? item.story!.split('\n').first : 'Diary entry');
                Share.share(text);
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: colors.danger),
              title: Text('Delete entry', style: typography.bodyMedium?.copyWith(color: colors.danger)),
              onTap: () {
                Navigator.of(ctx).pop();
                _confirmDelete(context, ref);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _confirmDelete(BuildContext context, WidgetRef ref) {
    showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surfaceContainer,
        title: Text(
          'Delete this entry?',
          style: typography.headlineSmall?.copyWith(color: colors.ink),
        ),
        content: Text(
          'This will permanently remove the entry, its photo/video, and encrypted files. This action cannot be undone.',
          style: typography.bodyMedium?.copyWith(color: colors.inkMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: typography.bodyMedium?.copyWith(color: colors.inkMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Delete', style: typography.bodyMedium?.copyWith(color: colors.danger, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    ).then((confirmed) async {
      if (confirmed == true) {
        try {
          await ref.read(entryRepositoryProvider).deleteEntry(item.id);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Entry deleted')),
            );
          }
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: const Text('Could not delete entry. Please try again.'), backgroundColor: colors.danger),
            );
          }
        }
      }
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final albums = ref.watch(albumsProvider).valueOrNull ?? [];
    final currentAlbum = albums.where((a) => a.id == item.albumId).firstOrNull;
    final displayAlbum = albumName ?? currentAlbum?.title ?? 'Album';

    // Headline: caption, or first line of story if no caption
    String? headline;
    if (item.caption != null && item.caption!.trim().isNotEmpty) {
      headline = item.caption!.trim();
    } else if (item.captionDecryptFailed) {
      headline = 'Unable to decrypt caption';
    } else if (item.story != null && item.story!.trim().isNotEmpty) {
      headline = item.story!.trim().split('\n').first;
    } else if (item.storyDecryptFailed) {
      headline = 'Unable to decrypt story';
    }

    // Effective date formatted
    String dateLabel = 'No date';
    if (!item.isUndated) {
      final effDate = item.effectiveDate;
      dateLabel = '${effDate.year}-${effDate.month.toString().padLeft(2, '0')}-${effDate.day.toString().padLeft(2, '0')}';
    }

    return ClayCard(
      variant: ClayVariant.defaultCard,
      padding: EdgeInsets.zero,
      onTap: () => context.push('/media/${item.id}', extra: item),
      onLongPress: () => _showContextMenu(context, ref),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 4 / 3,
            child: ClipRRect(
              borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.radiusCard)),
              child: Hero(
                tag: 'diary_media_${item.id}',
                child: DiaryThumb(
                  key: ValueKey('thumb_${item.id}'),
                  entry: item,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                        border: Border.all(
                          color: colors.primary.withValues(alpha: 0.25),
                          width: 0.5,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.folder_outlined, size: 12, color: colors.primary),
                          const SizedBox(width: 4),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 160),
                            child: Text(
                              displayAlbum,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: typography.bodySmall?.copyWith(
                                color: colors.primary,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (item.hasStory) ...[
                          Icon(Icons.notes, size: 14, color: colors.primaryDark),
                          const SizedBox(width: 6),
                        ],
                        const EncryptedBadge(variant: EncryptedBadgeVariant.compact),
                        const SizedBox(width: 8),
                        Text(
                          dateLabel,
                          style: typography.bodySmall?.copyWith(color: colors.inkMuted, fontSize: 11),
                        ),
                      ],
                    ),
                  ],
                ),
                if (headline != null && headline.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    headline,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: typography.headlineSmall?.copyWith(fontSize: 15, color: colors.ink),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
