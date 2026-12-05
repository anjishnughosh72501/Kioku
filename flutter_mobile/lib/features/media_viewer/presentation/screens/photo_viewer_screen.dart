/// PhotoViewerScreen — full-screen photo viewer with pinch-to-zoom,
/// swipe between album entries, auto-hiding controls, and swipe-down dismiss.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';
import 'package:share_plus/share_plus.dart';

import 'package:flutter_mobile/core/models/diary_entry.dart';
import 'package:flutter_mobile/core/providers.dart';
import 'package:flutter_mobile/core/theme/index.dart';
import 'package:flutter_mobile/features/media_viewer/presentation/widgets/edit_details_sheet.dart';
import 'package:flutter_mobile/shared/design_system/encrypted_badge.dart';

class PhotoViewerScreen extends ConsumerStatefulWidget {
  const PhotoViewerScreen({
    super.key,
    required this.mediaId,
    this.memory,
    this.albumMemories,
    this.initialIndex,
  });

  final String mediaId;
  final DiaryEntry? memory;
  final List<DiaryEntry>? albumMemories;
  final int? initialIndex;

  @override
  ConsumerState<PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends ConsumerState<PhotoViewerScreen>
    with SingleTickerProviderStateMixin {
  late final PageController _pageController;
  late final AnimationController _springController;
  final Map<String, Future<Uint8List>> _bytesCache = {};

  late List<DiaryEntry> _entriesList;
  late int _currentIndex;
  DiaryEntry? _activeEntry;

  double _dragOffset = 0.0;
  bool _isZoomed = false;
  bool _showOverlay = true;
  Timer? _hideOverlayTimer;

  @override
  void initState() {
    super.initState();

    _springController = AnimationController.unbounded(vsync: this)
      ..addListener(() {
        setState(() {
          _dragOffset = _springController.value;
        });
      });

    if (widget.albumMemories != null && widget.albumMemories!.isNotEmpty) {
      _entriesList = List.of(widget.albumMemories!);
      _currentIndex = widget.initialIndex ??
          _entriesList.indexWhere((m) => m.id == widget.mediaId).clamp(0, _entriesList.length - 1);
    } else if (widget.memory != null) {
      _entriesList = [widget.memory!];
      _currentIndex = 0;
    } else {
      _entriesList = [];
      _currentIndex = 0;
    }

    _activeEntry = _entriesList.isNotEmpty ? _entriesList[_currentIndex] : widget.memory;
    _pageController = PageController(initialPage: _currentIndex);
    _startOverlayTimer();
  }

  @override
  void dispose() {
    _hideOverlayTimer?.cancel();
    _pageController.dispose();
    _springController.dispose();
    super.dispose();
  }

  void _startOverlayTimer() {
    _hideOverlayTimer?.cancel();
    _hideOverlayTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && !_isZoomed) {
        setState(() => _showOverlay = false);
      }
    });
  }

  void _toggleOverlay() {
    setState(() {
      _showOverlay = !_showOverlay;
      if (_showOverlay) {
        _startOverlayTimer();
      } else {
        _hideOverlayTimer?.cancel();
      }
    });
  }

  String get _activeMediaId {
    return _activeEntry?.id ?? widget.mediaId;
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    setState(() {
      _dragOffset += details.primaryDelta ?? 0.0;
      if (_dragOffset < 0) _dragOffset = 0;
    });
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0.0;
    if (_dragOffset > 130 || velocity > 650) {
      HapticFeedback.lightImpact();
      context.pop();
    } else {
      const spring = SpringDescription(
        mass: 1.0,
        stiffness: 320.0,
        damping: 25.0,
      );
      final simulation = SpringSimulation(spring, _dragOffset, 0.0, velocity);
      _springController.animateWith(simulation);
    }
  }

  Future<Uint8List> _getBytesForEntry(String entryId) {
    return _bytesCache.putIfAbsent(entryId, () => ref.read(entryRepositoryProvider).mediaBytes(entryId));
  }

  void _showMoreMenu(BuildContext context, DiaryEntry? item) {
    final colors = context.kiokuColors;
    final typography = Theme.of(context).textTheme;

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
              leading: Icon(Icons.edit_note, color: colors.ink),
              title: Text('Edit Details', style: typography.bodyMedium?.copyWith(color: colors.ink)),
              onTap: () {
                Navigator.of(ctx).pop();
                _editDetails(context, item);
              },
            ),
            ListTile(
              leading: Icon(Icons.share_outlined, color: colors.ink),
              title: Text('Share', style: typography.bodyMedium?.copyWith(color: colors.ink)),
              onTap: () async {
                Navigator.of(ctx).pop();
                _shareCurrentEntry(item);
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: colors.danger),
              title: Text('Delete Entry', style: typography.bodyMedium?.copyWith(color: colors.danger)),
              onTap: () {
                Navigator.of(ctx).pop();
                _confirmDeleteAndPop();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _editDetails(BuildContext context, DiaryEntry? item) async {
    final entry = item ?? _activeEntry;
    if (entry == null) return;

    final updated = await EditDetailsSheet.showForEntry(context, entry);
    if (!mounted) return;
    if (updated != null) {
      setState(() {
        _activeEntry = entry.copyWith(
          diaryDate: updated.diaryDateString,
          caption: updated.caption,
          story: updated.story,
          needsDetails: false,
        );
        if (_currentIndex < _entriesList.length) {
          _entriesList[_currentIndex] = _activeEntry!;
        }
      });
      ScaffoldMessenger.of(this.context).showSnackBar(
        const SnackBar(content: Text('Details saved')),
      );
    }
  }

  Future<void> _shareCurrentEntry(DiaryEntry? item) async {
    final entry = item ?? _activeEntry;
    final text = entry?.caption ?? (entry?.hasStory ?? false ? entry!.story!.split('\n').first : 'Kioku diary memory');
    Share.share(text);
  }

  Future<void> _confirmDeleteAndPop() async {
    final colors = context.kiokuColors;
    final typography = Theme.of(context).textTheme;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: colors.surfaceContainer,
        title: Text('Delete entry?', style: typography.headlineSmall?.copyWith(color: colors.ink)),
        content: Text(
          'This will permanently delete this photo and all its details.',
          style: typography.bodyMedium?.copyWith(color: colors.inkMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text('Cancel', style: typography.bodyMedium?.copyWith(color: colors.inkMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: Text('Delete', style: typography.bodyMedium?.copyWith(color: colors.danger, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      try {
        await ref.read(entryRepositoryProvider).deleteEntry(_activeMediaId);
        if (!mounted) return;
        context.pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Entry deleted')),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: const Text('Could not delete photo. Please try again.'), backgroundColor: colors.danger),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.kiokuColors;
    final typography = Theme.of(context).textTheme;
    final activeItem = _activeEntry;

    final albums = ref.watch(albumsProvider).valueOrNull ?? [];
    final currentAlbum = albums.where((a) => a.id == activeItem?.albumId).firstOrNull;
    final albumTitle = currentAlbum?.title ?? 'Diary';

    final bgOpacity = ((1.0 - (_dragOffset / 300.0)).clamp(0.0, 1.0));

    // Formatted date
    String dateLabel = 'No date';
    final effDate = activeItem?.effectiveDate;
    if (effDate != null) {
      dateLabel = '${effDate.year}-${effDate.month.toString().padLeft(2, '0')}-${effDate.day.toString().padLeft(2, '0')}';
    }

    return Scaffold(
      backgroundColor: Colors.black.withValues(alpha: bgOpacity),
      body: GestureDetector(
        onTap: _toggleOverlay,
        onVerticalDragUpdate: _isZoomed ? null : _onVerticalDragUpdate,
        onVerticalDragEnd: _isZoomed ? null : _onVerticalDragEnd,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Interactive PhotoView Gallery
            Transform.translate(
              offset: Offset(0, _dragOffset),
              child: _entriesList.isNotEmpty
                  ? PhotoViewGallery.builder(
                      itemCount: _entriesList.length,
                      pageController: _pageController,
                      builder: (ctx, index) {
                        final entry = _entriesList[index];
                        return PhotoViewGalleryPageOptions.customChild(
                          child: FutureBuilder<Uint8List>(
                            future: _getBytesForEntry(entry.id),
                            builder: (context, snapshot) {
                              if (snapshot.connectionState == ConnectionState.waiting) {
                                return const Center(
                                  child: CircularProgressIndicator(color: Colors.white70),
                                );
                              }
                              if (snapshot.hasError || !snapshot.hasData) {
                                return Center(
                                  child: Icon(Icons.broken_image_outlined, size: 56, color: colors.inkSubtle),
                                );
                              }
                              return Image.memory(
                                snapshot.data!,
                                fit: BoxFit.contain,
                              );
                            },
                          ),
                          minScale: PhotoViewComputedScale.contained,
                          maxScale: PhotoViewComputedScale.covered * 3.0,
                          heroAttributes: PhotoViewHeroAttributes(tag: 'diary_media_${entry.id}'),
                        );
                      },
                      onPageChanged: (index) {
                        setState(() {
                          _currentIndex = index;
                          _activeEntry = _entriesList[index];
                        });
                      },
                      scaleStateChangedCallback: (state) {
                        setState(() {
                          _isZoomed = state != PhotoViewScaleState.initial;
                        });
                      },
                    )
                  : Center(
                      child: FutureBuilder<Uint8List>(
                        future: _getBytesForEntry(widget.mediaId),
                        builder: (context, snapshot) {
                          if (snapshot.connectionState == ConnectionState.waiting) {
                            return const Center(child: CircularProgressIndicator(color: Colors.white70));
                          }
                          if (snapshot.hasError || !snapshot.hasData) {
                            return Center(
                              child: Icon(Icons.broken_image_outlined, size: 56, color: colors.inkSubtle),
                            );
                          }
                          return PhotoView(
                            imageProvider: MemoryImage(snapshot.data!),
                            minScale: PhotoViewComputedScale.contained,
                            maxScale: PhotoViewComputedScale.covered * 3.0,
                            heroAttributes: PhotoViewHeroAttributes(tag: 'diary_media_${widget.mediaId}'),
                            scaleStateChangedCallback: (state) {
                              setState(() {
                                _isZoomed = state != PhotoViewScaleState.initial;
                              });
                            },
                          );
                        },
                      ),
                    ),
            ),

            // Top overlay bar
            AnimatedPositioned(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              top: _showOverlay ? 0 : -100,
              left: 0,
              right: 0,
              child: Opacity(
                opacity: bgOpacity,
                child: SafeArea(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.7),
                          Colors.black.withValues(alpha: 0.3),
                          Colors.transparent,
                        ],
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            IconButton(
                              icon: const Icon(Icons.arrow_back, color: Colors.white, size: 24),
                              onPressed: () => context.pop(),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                              ),
                              child: Text(
                                albumTitle,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            const EncryptedBadge(variant: EncryptedBadgeVariant.compact),
                            const SizedBox(width: 4),
                            IconButton(
                              icon: const Icon(Icons.more_vert_rounded, color: Colors.white, size: 24),
                              tooltip: 'More options',
                              onPressed: () => _showMoreMenu(context, activeItem),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Bottom overlay bar
            AnimatedPositioned(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              bottom: _showOverlay ? 0 : -200,
              left: 0,
              right: 0,
              child: Opacity(
                opacity: bgOpacity,
                child: SafeArea(
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.9),
                          Colors.black.withValues(alpha: 0.5),
                          Colors.transparent,
                        ],
                        stops: const [0.0, 0.7, 1.0],
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (activeItem?.caption != null && activeItem!.caption!.isNotEmpty) ...[
                                Text(
                                  activeItem.caption!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: typography.headlineSmall?.copyWith(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 4),
                              ],
                              if (activeItem?.story != null && activeItem!.story!.isNotEmpty) ...[
                                Text(
                                  activeItem.story!,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: typography.bodyMedium?.copyWith(
                                    color: Colors.white.withValues(alpha: 0.9),
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 4),
                              ],
                              Row(
                                children: [
                                  if (activeItem?.hasStory ?? false) ...[
                                    const Icon(Icons.notes, color: Colors.white70, size: 14),
                                    const SizedBox(width: 4),
                                  ],
                                  Text(
                                    dateLabel,
                                    style: typography.bodySmall?.copyWith(
                                      color: Colors.white.withValues(alpha: 0.7),
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        IconButton(
                          onPressed: () => _editDetails(context, activeItem),
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.white.withValues(alpha: 0.18),
                            padding: const EdgeInsets.all(12),
                          ),
                          tooltip: 'Edit Details',
                          icon: const Icon(
                            Icons.edit_note,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
