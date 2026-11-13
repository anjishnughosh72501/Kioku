/// AlbumDetailScreen — Displays the memories for a specific album in a 2x2 grid.
library;

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import 'package:flutter_mobile/core/models/memory.dart';
import 'package:flutter_mobile/core/providers.dart';
import 'package:flutter_mobile/core/theme/index.dart';
import 'package:flutter_mobile/shared/widgets/drive_thumb.dart';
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
  ) async {
    final hasThumb = album.thumbnailPath != null &&
        album.thumbnailPath!.isNotEmpty &&
        File(album.thumbnailPath!).existsSync();

    if (hasThumb) {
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

    final memoriesAsync = ref.watch(albumMemoriesProvider(widget.albumId));
    final memories = memoriesAsync.valueOrNull ?? [];
    final hasCover = currentAlbum.thumbnailPath != null &&
        currentAlbum.thumbnailPath!.isNotEmpty &&
        File(currentAlbum.thumbnailPath!).existsSync();

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(albumMemoriesProvider(widget.albumId));
            await ref.read(albumMemoriesProvider(widget.albumId).future);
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
                      if (hasCover)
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
                    onPressed: () => _pickThumbnail(context, ref, currentAlbum),
                  ),
                  const SizedBox(width: 4),
                ],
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
                        '${memories.length} ${memories.length == 1 ? "entry" : "entries"}',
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
              if (memoriesAsync.isLoading && memories.isEmpty)
                SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator(color: colors.primary)),
                )
              else if (memories.isEmpty)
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
                        final memory = memories[index];
                        return RepaintBoundary(
                          key: ValueKey(memory.id),
                          child: GestureDetector(
                            onTap: () => context.push('/media/${memory.id}', extra: memory),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(AppTheme.radiusPhoto),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  DriveThumb(memory: memory),
                                  if (memory.isVideo)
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
                      childCount: memories.length,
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
