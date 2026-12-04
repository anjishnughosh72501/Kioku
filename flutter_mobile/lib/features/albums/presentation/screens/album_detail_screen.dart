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
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 400) {
      ref.read(paginatedEntriesPagerProvider(widget.albumId).notifier).loadMore();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _renameAlbum(BuildContext context, WidgetRef ref, Album album) async {
    final colors = context.kiokuColors;
    final typography = Theme.of(context).textTheme;
    final controller = TextEditingController(text: album.title);

    final newName = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: colors.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusCard),
        ),
        title: Text(
          'Rename Album',
          style: typography.headlineSmall?.copyWith(color: colors.ink),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Album Name',
            labelStyle: TextStyle(color: colors.inkMuted),
            focusedBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: colors.primary),
            ),
          ),
          style: TextStyle(color: colors.ink),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text('Cancel', style: TextStyle(color: colors.inkMuted)),
          ),
          TextButton(
            onPressed: () {
              final text = controller.text.trim();
              if (text.isNotEmpty) {
                Navigator.of(dialogCtx).pop(text);
              }
            },
            child: Text(
              'Save',
              style: TextStyle(color: colors.primaryDark, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (newName != null && newName.isNotEmpty && context.mounted) {
      await ref.read(entryRepositoryProvider).renameAlbum(album.id, newName);
      await ref.read(albumsProvider.notifier).refresh();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Album renamed to "$newName"')),
        );
      }
    }
  }

  Future<void> _deleteAlbum(BuildContext context, WidgetRef ref, Album album) async {
    final colors = context.kiokuColors;
    final typography = Theme.of(context).textTheme;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: colors.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusCard),
        ),
        title: Text(
          'Delete "${album.title}"?',
          style: typography.headlineSmall?.copyWith(color: colors.danger),
        ),
        content: Text(
          'This will permanently delete this album and all its encrypted photos, videos, and stories. This action cannot be undone.',
          style: typography.bodyMedium?.copyWith(color: colors.inkMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text('Cancel', style: TextStyle(color: colors.inkMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: Text(
              'Delete Album',
              style: TextStyle(color: colors.danger, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await ref.read(entryRepositoryProvider).deleteAlbum(album.id);
      await ref.read(albumsProvider.notifier).refresh();

      final currentActiveId = ref.read(activeAlbumProvider);
      if (currentActiveId == album.id) {
        final remaining = ref.read(albumsProvider).valueOrNull ?? [];
        final nextId = remaining.where((a) => a.id != album.id).firstOrNull?.id;
        ref.read(activeAlbumProvider.notifier).set(nextId);
      }

      if (context.mounted) {
        context.pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Album "${album.title}" deleted')),
        );
      }
    }
  }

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

    final entriesAsync = ref.watch(paginatedEntriesProvider(widget.albumId));
    final entries = entriesAsync.valueOrNull ?? [];
    final pagerState = ref.watch(paginatedEntriesPagerProvider(widget.albumId));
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
            ref.read(paginatedEntriesPagerProvider(widget.albumId).notifier).reset();
            ref.invalidate(diaryEntriesProvider(widget.albumId));
            ref.invalidate(albumCoverProvider(widget.albumId));
            await ref.read(diaryEntriesProvider(widget.albumId).future);
          },
          color: colors.primary,
          child: CustomScrollView(
            controller: _scrollController,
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
                  PopupMenuButton<String>(
                    tooltip: 'Album Options',
                    icon: const Icon(Icons.more_vert, color: Colors.white),
                    color: colors.surfaceContainer,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppTheme.radiusCard),
                    ),
                    onSelected: (value) {
                      switch (value) {
                        case 'rename':
                          _renameAlbum(context, ref, currentAlbum);
                          break;
                        case 'cover':
                          _pickThumbnail(context, ref, currentAlbum, hasCover);
                          break;
                        case 'delete':
                          _deleteAlbum(context, ref, currentAlbum);
                          break;
                      }
                    },
                    itemBuilder: (ctx) => [
                      PopupMenuItem(
                        value: 'rename',
                        child: Row(
                          children: [
                            Icon(Icons.drive_file_rename_outline, color: colors.ink, size: 20),
                            const SizedBox(width: 12),
                            Text('Rename Album', style: TextStyle(color: colors.ink)),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'cover',
                        child: Row(
                          children: [
                            Icon(Icons.image_outlined, color: colors.ink, size: 20),
                            const SizedBox(width: 12),
                            Text(hasCover ? 'Change Cover Photo' : 'Set Cover Photo',
                                style: TextStyle(color: colors.ink)),
                          ],
                        ),
                      ),
                      const PopupMenuDivider(),
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(Icons.delete_outline, color: colors.danger, size: 20),
                            const SizedBox(width: 12),
                            Text('Delete Album', style: TextStyle(color: colors.danger, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ],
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
                        context.push('/fill-in-details', extra: widget.albumId);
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
              if (pagerState.isLoadingMore)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
