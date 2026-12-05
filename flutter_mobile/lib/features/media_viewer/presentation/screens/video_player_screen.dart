/// VideoPlayerScreen — full-screen video player for private diary videos
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';
import 'package:chewie/chewie.dart';
import 'package:share_plus/share_plus.dart';

import 'package:flutter_mobile/core/models/diary_entry.dart';
import 'package:flutter_mobile/core/models/entry_details.dart';
import 'package:flutter_mobile/core/providers.dart';
import 'package:flutter_mobile/core/repositories/entry_repository_impl.dart';
import 'package:flutter_mobile/core/theme/index.dart';
import 'package:flutter_mobile/core/utils/secure_delete.dart';
import 'package:flutter_mobile/features/media_viewer/presentation/widgets/edit_details_sheet.dart';

class VideoPlayerScreen extends ConsumerStatefulWidget {
  const VideoPlayerScreen({super.key, required this.mediaId, this.memory});

  final String mediaId;
  final DiaryEntry? memory;

  static Future<void> sweepStaleTempVideos([Directory? targetDir]) async {
    try {
      final cacheDir = targetDir ?? await EntryRepositoryImpl.defaultVideoCacheDir();
      if (!cacheDir.existsSync()) return;
      final isDedicatedCache = cacheDir.uri.pathSegments
          .where((s) => s.isNotEmpty)
          .lastOrNull == 'kioku_video_cache';
      final entities = cacheDir.listSync();
      for (final entity in entities) {
        if (entity is File) {
          final name = entity.uri.pathSegments.last;
          if (isDedicatedCache || name.startsWith('dec_')) {
            try {
              SecureDelete.secureDeleteFileSync(entity);
            } catch (_) {}
          }
        }
      }
    } catch (_) {}
  }

  @override
  ConsumerState<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends ConsumerState<VideoPlayerScreen> {
  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  File? _decryptedTempFile;
  DiaryEntry? _entry;
  bool _initialized = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _entry = widget.memory;
    VideoPlayerScreen.sweepStaleTempVideos();
    _initializePlayer();
  }

  void _cleanupTempFile() {
    try {
      if (_decryptedTempFile != null && _decryptedTempFile!.existsSync()) {
        SecureDelete.secureDeleteFileSync(_decryptedTempFile!);
      }
    } catch (_) {}
    _decryptedTempFile = null;
  }

  Future<void> _initializePlayer() async {
    try {
      final repo = ref.read(entryRepositoryProvider);
      final tempFile = await repo.decryptVideoToTemp(widget.mediaId);
      _decryptedTempFile = tempFile;

      _entry ??= await repo.getEntry(widget.mediaId);

      final controller = VideoPlayerController.file(tempFile);
      _videoController = controller;
      await controller.initialize();

      if (!mounted) return;

      _chewieController = ChewieController(
        videoPlayerController: controller,
        autoPlay: true,
        looping: false,
        aspectRatio: controller.value.aspectRatio,
        placeholder: Container(
          color: Colors.black,
          child: Center(
            child: CircularProgressIndicator(color: context.kiokuColors.primary),
          ),
        ),
        errorBuilder: (context, errorMessage) => Center(
          child: Text(errorMessage, style: const TextStyle(color: Colors.white)),
        ),
        materialProgressColors: ChewieProgressColors(
          playedColor: context.kiokuColors.primary,
          handleColor: context.kiokuColors.primary,
          bufferedColor: context.kiokuColors.primary.withValues(alpha: 0.5),
          backgroundColor: Colors.white.withValues(alpha: 0.3),
        ),
      );

      setState(() => _initialized = true);
    } catch (e) {
      _cleanupTempFile();
      if (mounted) {
        setState(() => _error = 'Could not load video');
      }
      _videoController?.dispose();
      _videoController = null;
    }
  }

  @override
  void dispose() {
    _videoController?.dispose();
    _chewieController?.dispose();
    _cleanupTempFile();
    super.dispose();
  }

  void _showMoreMenu(BuildContext context) {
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
                _editDetails(context);
              },
            ),
            ListTile(
              leading: Icon(Icons.share_outlined, color: colors.ink),
              title: Text('Share', style: typography.bodyMedium?.copyWith(color: colors.ink)),
              onTap: () {
                Navigator.of(ctx).pop();
                final text = _entry?.caption ?? 'Kioku video';
                Share.share(text);
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: colors.danger),
              title: Text('Delete Video', style: typography.bodyMedium?.copyWith(color: colors.danger)),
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

  Future<void> _editDetails(BuildContext context) async {
    final entry = _entry;
    final initialDetails = EntryDetails(
      date: entry?.effectiveDate,
      caption: entry?.caption,
      story: entry?.story,
    );

    final updated = await EditDetailsSheet.show(
      context,
      entryId: widget.mediaId,
      initialDetails: initialDetails,
      captionLocked: entry?.captionDecryptFailed ?? false,
      storyLocked: entry?.storyDecryptFailed ?? false,
    );

    if (!mounted) return;
    if (updated != null) {
      setState(() {
        if (_entry != null) {
          _entry = _entry!.copyWith(
            diaryDate: updated.diaryDateString,
            caption: updated.caption,
            story: updated.story,
            needsDetails: false,
          );
        }
      });
      ScaffoldMessenger.of(this.context).showSnackBar(
        const SnackBar(content: Text('Details saved')),
      );
    }
  }

  Future<void> _confirmDeleteAndPop() async {
    final colors = context.kiokuColors;
    final typography = Theme.of(context).textTheme;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: colors.surfaceContainer,
        title: Text('Delete video?', style: typography.headlineSmall?.copyWith(color: colors.ink)),
        content: Text(
          'This will permanently delete this video entry and all its details.',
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
        await ref.read(entryRepositoryProvider).deleteEntry(widget.mediaId);
        if (!mounted) return;
        context.pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Video deleted')),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: const Text('Could not delete video. Please try again.'), backgroundColor: colors.danger),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.kiokuColors;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          if (_error != null)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.videocam_off_outlined, size: 56, color: Colors.white38),
                  const SizedBox(height: 12),
                  Text(_error!, style: const TextStyle(color: Colors.white70)),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.primary,
                      foregroundColor: colors.brightness == Brightness.dark
                          ? const Color(0xFF140E0A)
                          : Colors.white,
                    ),
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Retry'),
                    onPressed: () {
                      setState(() {
                        _error = null;
                        _initialized = false;
                      });
                      _initializePlayer();
                    },
                  ),
                ],
              ),
            )
          else if (_initialized && _chewieController != null)
            Chewie(controller: _chewieController!)
          else
            Center(
              child: CircularProgressIndicator(color: colors.primary),
            ),
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacingSm, vertical: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white, size: 28),
                      tooltip: 'Back',
                      onPressed: () => context.pop(),
                    ),
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.more_vert_rounded, color: Colors.white, size: 26),
                          tooltip: 'Options',
                          onPressed: () => _showMoreMenu(context),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
