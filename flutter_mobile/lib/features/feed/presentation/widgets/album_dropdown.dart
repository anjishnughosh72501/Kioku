import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_mobile/core/models/memory.dart';
import 'package:flutter_mobile/core/providers.dart';
import 'package:flutter_mobile/core/theme/index.dart';
import 'package:flutter_mobile/shared/widgets/create_album_dialog.dart';

/// Compact album switcher shown in the feed header.
class AlbumDropdown extends ConsumerWidget {
  const AlbumDropdown({
    super.key,
    required this.albums,
    required this.activeAlbumId,
    required this.colors,
    required this.typography,
  });

  final List<Album> albums;
  final String? activeAlbumId;
  final AppColors colors;
  final TextTheme typography;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAll = activeAlbumId == null || activeAlbumId == 'all' || activeAlbumId!.isEmpty;
    final current = isAll ? null : albums.where((a) => a.id == activeAlbumId).firstOrNull;
    final effectiveColors = (!isAll && activeAlbumId != null)
        ? colors.withAlbumTint(activeAlbumId!)
        : colors;

    final label = isAll ? 'All Memories' : (current?.title ?? 'Album');

    return InkWell(
      onTap: () => _showPicker(context, ref),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: typography.bodyMedium?.copyWith(
                  color: effectiveColors.accentDark,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: effectiveColors.accentDark,
            ),
          ],
        ),
      ),
    );
  }

  void _showPicker(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.radiusModal)),
      ),
      backgroundColor: colors.surfaceContainer,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.spacingLg,
                AppTheme.spacingLg,
                AppTheme.spacingLg,
                AppTheme.spacingSm,
              ),
              child: Text(
                'Switch Album',
                style: typography.headlineSmall?.copyWith(
                  color: colors.ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ListTile(
              leading: Icon(
                Icons.collections_bookmark_outlined,
                color: activeAlbumId == null ? colors.primary : colors.inkMuted,
              ),
              title: Text(
                'All Memories',
                style: typography.bodyMedium?.copyWith(
                  color: colors.ink,
                  fontWeight: activeAlbumId == null ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
              trailing: activeAlbumId == null
                  ? Icon(Icons.check_circle, color: colors.primary, size: 20)
                  : null,
              onTap: () {
                ref.read(activeAlbumProvider.notifier).set(null);
                Navigator.of(sheetContext).pop();
              },
            ),
            const Divider(height: 1),
            ...albums.map((album) {
              final selected = album.id == activeAlbumId;
              final rowColors = colors.withAlbumTint(album.id);
              return ListTile(
                leading: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: rowColors.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    selected ? Icons.folder_special : Icons.folder_outlined,
                    color: selected ? rowColors.primaryDark : colors.inkMuted,
                    size: 20,
                  ),
                ),
                title: Text(
                  album.title,
                  style: typography.bodyMedium?.copyWith(
                    color: colors.ink,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                trailing: selected
                    ? Icon(Icons.check_circle, color: rowColors.primaryDark, size: 20)
                    : null,
                onTap: () {
                  ref.read(activeAlbumProvider.notifier).set(album.id);
                  Navigator.of(sheetContext).pop();
                },
              );
            }),
            ListTile(
              leading: Icon(Icons.create_new_folder_outlined, color: colors.accent),
              title: Text(
                'New album…',
                style: typography.bodyMedium?.copyWith(color: colors.accentDark),
              ),
              onTap: () async {
                Navigator.of(sheetContext).pop();
                final name = await CreateAlbumDialog.show(context);
                if (name != null && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Album "$name" created')),
                  );
                }
              },
            ),
            const SizedBox(height: AppTheme.spacingMd),
          ],
        ),
      ),
    );
  }
}
