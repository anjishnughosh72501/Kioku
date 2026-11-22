/// AlbumDetailScreen — Displays the entries for a specific album in a 2x2 grid.
library;

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import 'package:flutter_mobile/core/models/album.dart';
import 'package:flutter_mobile/core/providers.dart';
import 'package:flutter_mobile/core/theme/index.dart';
import 'package:flutter_mobile/features/albums/presentation/screens/fill_in_details_screen.dart';
import 'package:flutter_mobile/shared/widgets/diary_thumb.dart';
import 'package:flutter_mobile/shared/design_system/index.dart';

class AlbumDetailScreen extends ConsumerStatefulWidget {
  const AlbumDetailScreen({
    super.key,
    required this.albumId,
    this.album,
  });

  final String albumId;
  final Album? album;

  @override
  ConsumerState<AlbumDetailScreen> createState() => _AlbumDetailScreenState();
}

class _AlbumDetailScreenState extends ConsumerState<AlbumDetailScreen> {
  Future<void> _pickThumbnail(
    BuildContext context,
    WidgetRef ref,
    Album album,
    bool hasCover,
  ) async {
    if (hasCover) {
      final action = await showModalBottomSheet<String>(
        context: context,
        backgroundColor: Colors.transparent,
        builder: (ctx) {
          final colors = ctx.kiokuColors;
          return Container(
            decoration: BoxDecoration(
              color: colors.surfaceContainer,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 8),
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.divider,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    leading: Icon(Icons.photo_library_outlined, color: colors.primary),
                    title: const Text('Change Cover Photo'),
                    onTap: () => Navigator.pop(ctx, 'change'),
                  ),
                  ListTile(
                    leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
                    title: const Text('Remove Cover Photo', style: TextStyle(color: Colors.redAccent)),
                    onTap: () => Navigator.pop(ctx, 'remove'),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          );
        },
      );

      if (!context.mounted) return;

      if (action == 'remove') {
        await ref.read(albumsProvider.notifier).setAlbumThumbnail(album.id, null);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Cover photo removed')),
          );
        }
        return;
      } else if (action != 'change') {
        return;
      }
    }

    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      imageQuality: 85,
    );

    if (picked != null && context.mounted) {
      await ref.read(albumsProvider.notifier).setAlbumThumbnail(album.id, picked.path);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Cover photo updated for "${album.title}"')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.kiokuColors;
    final typography = Theme.of(context).textTheme;

    final albumsList = ref.watch(albumsProvider).valueOrNull ?? [];
    final currentAlbum = albumsList.firstWhere(
      (a) => a.id == widget.albumId,
      orElse: () => widget.album ?? Album(id: widget.albumId, name: 'Album'),
    );

    final entriesAsync = ref.watch(diaryEntriesProvider(widget.albumId));
    final entries = entriesAsync.valueOrNull ?? [];
    final needsDetailsCount = ref.watch(needsDetailsCountProvider(widget.albumId)).valueOrNull ?? 0;

    final coverAsync = ref.watch(albumCoverProvider(widget.albumId));
    final coverBytes = coverAsync.valueOrNull;
    final hasFileCover = currentAlbum.thumbnailPath != null &&
        currentAlbum.thumbnailPath!.isNotEmpty &&
        File(currentAlbum.thumbnailPath!).existsSync();
    final hasCover = coverBytes != null || hasFileCover;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(diaryEntriesProvider(widget.albumId));
            ref.invalidate(albumCoverProvider(widget.albumId));
            await ref.read(diaryEntriesProvider(widget.albumId).future);
          },
          color: colors.primary,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverAppBar(
                expandedHeight: 220,
                pinned: true,
                stretch: true,
                backgroundColor: colors.surfaceContainer,
                leading: IconButton(
                  icon: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.4),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
                  ),
                  onPressed: () => context.pop(),
                ),
                flexibleSpace: FlexibleSpaceBar(
                  titlePadding: const EdgeInsets.only(left: 56, bottom: 16, right: 16),
                  title: Text(
                    currentAlbum.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: typography.titleLarge?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      shadows: [
                        Shadow(
                          color: Colors.black.withValues(alpha: 0.6),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                  background: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (coverBytes != null)
                        Image.memory(
                          coverBytes,
                          fit: BoxFit.cover,
                        )
                      else if (hasFileCover)
                        Image.file(
                          File(currentAlbum.thumbnailPath!),
                          fit: BoxFit.cover,
                        )
                      else
                        Container(
                          color: colors.primary.withValues(alpha: 0.2),
                          child: Icon(
                            Icons.collections_bookmark_outlined,
                            size: 64,
                            color: colors.primary.withValues(alpha: 0.5),
                          ),
                        ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.4),
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.7),
                            ],
                            stops: const [0.0, 0.5, 1.0],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  IconButton(
                    tooltip: 'Add Entry',
                    icon: const Icon(Icons.add_photo_alternate_outlined, color: Colors.white),
                    onPressed: () => context.push('/upload'),
                  ),
                  IconButton(
                    tooltip: hasCover ? 'Change Cover Photo' : 'Set Cover Photo',
                    icon: Icon(
                      hasCover ? Icons.edit_outlined : Icons.image_outlined,
                      color: Colors.white,
                    ),
                    onPressed: () => _pickThumbnail(context, ref, currentAlbum, hasCover),
                  ),
                  const SizedBox(width: 4),
                ],
              ),

              // Needs Details Banner
              if (needsDetailsCount > 0)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(AppTheme.spacingMd, 12, AppTheme.spacingMd, 4),
                    child: InkWell(
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => FillInDetailsScreen(albumId: widget.albumId),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                          border: Border.all(color: colors.primary.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.edit_note_rounded, size: 16, color: colors.primary),
                            const SizedBox(width: 6),
                            Text(
                              '$needsDetailsCount need details',
                              style: typography.bodyMedium?.copyWith(
                                color: colors.primary,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                            const Spacer(),
                            Icon(Icons.arrow_forward_ios_rounded, size: 12, color: colors.primary),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

              // Status Bar
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppTheme.spacingMd,
                    AppTheme.spacingMd,
                    AppTheme.spacingMd,
                    AppTheme.spacingSm,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${entries.length} ${entries.length == 1 ? "entry" : "entries"}',
                        style: typography.bodySmall?.copyWith(
                          color: colors.inkMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // 2x2 Photo Grid
              if (entriesAsync.isLoading && entries.isEmpty)
                SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator(color: colors.primary)),
                )
              else if (entries.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: KiokuEmptyState(
                    icon: Icons.photo_outlined,
                    title: 'No entries in this album',
                    subtitle: 'Add photos or stories to "${currentAlbum.title}".',
                    buttonText: 'Add Entry',
                    onButtonPressed: () => context.push('/upload'),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.all(AppTheme.spacingSm),
                  sliver: SliverGrid(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 3,
                      mainAxisSpacing: 3,
                      childAspectRatio: 1.0,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final entry = entries[index];
                        return RepaintBoundary(
                          key: ValueKey(entry.id),
                          child: GestureDetector(
                            onTap: () => context.push('/media/${entry.id}', extra: entry),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(AppTheme.radiusPhoto),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  DiaryThumb(entry: entry),
                                  if (entry.isVideo)
                                    Align(
                                      alignment: Alignment.center,
                                      child: Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(alpha: 0.5),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(Icons.play_arrow, color: Colors.white, size: 24),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                      childCount: entries.length,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
