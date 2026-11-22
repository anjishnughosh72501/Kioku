/// DiaryThumb — renders an encrypted diary entry thumbnail using EntryRepository
library;

import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_mobile/core/models/diary_entry.dart';
import 'package:flutter_mobile/core/providers.dart';
import 'package:flutter_mobile/core/theme/index.dart';

class DiaryThumb extends ConsumerStatefulWidget {
  const DiaryThumb({
    super.key,
    required this.entry,
    this.fit = BoxFit.cover,
  });

  final DiaryEntry entry;
  final BoxFit fit;

  @override
  ConsumerState<DiaryThumb> createState() => _DiaryThumbState();
}

class _DiaryThumbState extends ConsumerState<DiaryThumb> {
  static final Map<String, Uint8List> _thumbCache = {};

  Uint8List? _bytes;
  bool _isLoading = false;
  String? _loadedEntryId;

  @override
  void initState() {
    super.initState();
    _loadBytes();
  }

  @override
  void didUpdateWidget(covariant DiaryThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry.id != widget.entry.id) {
      _loadBytes();
    }
  }

  void _loadBytes() {
    final entry = widget.entry;
    _loadedEntryId = entry.id;

    final cached = _thumbCache[entry.id];
    if (cached != null) {
      setState(() {
        _bytes = cached;
        _isLoading = false;
      });
      return;
    }

    setState(() {
      _bytes = null;
      _isLoading = true;
    });

    final targetId = entry.id;
    ref.read(entryRepositoryProvider).thumbnailBytes(targetId).then((bytes) {
      if (!mounted || _loadedEntryId != targetId) return;
      if (bytes != null && bytes.isNotEmpty) {
        _thumbCache[targetId] = bytes;
        setState(() {
          _bytes = bytes;
          _isLoading = false;
        });
      } else {
        if (!entry.isVideo) {
          ref.read(entryRepositoryProvider).mediaBytes(targetId).then((mBytes) {
            if (!mounted || _loadedEntryId != targetId) return;
            if (mBytes.isNotEmpty) {
              _thumbCache[targetId] = mBytes;
              setState(() {
                _bytes = mBytes;
                _isLoading = false;
              });
            } else {
              setState(() {
                _isLoading = false;
              });
            }
          }).catchError((_) {
            if (!mounted || _loadedEntryId != targetId) return;
            setState(() {
              _isLoading = false;
            });
          });
        } else {
          setState(() {
            _isLoading = false;
          });
        }
      }
    }).catchError((_) {
      if (!mounted || _loadedEntryId != targetId) return;
      setState(() {
        _isLoading = false;
      });
    });
  }

  Widget _buildFallback(AppColors colors, bool isVideo) {
    return Container(
      color: colors.surfaceContainerLow,
      child: Center(
        child: Icon(
          isVideo ? Icons.movie_outlined : Icons.image_outlined,
          size: 40,
          color: colors.inkSubtle,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.kiokuColors;
    final entry = widget.entry;

    if (_bytes != null) {
      final img = Image.memory(
        _bytes!,
        key: ValueKey('img_${entry.id}'),
        fit: widget.fit,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        semanticLabel: entry.caption ?? 'Diary entry',
        errorBuilder: (context, error, stackTrace) =>
            _buildFallback(colors, entry.isVideo),
      );
      if (entry.isVideo) {
        return Stack(
          key: ValueKey('video_${entry.id}'),
          fit: StackFit.expand,
          children: [
            img,
            Center(
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.play_arrow, color: Colors.white, size: 28),
              ),
            ),
          ],
        );
      }
      return img;
    }

    if (entry.isVideo) {
      return Stack(
        key: ValueKey('video_${entry.id}'),
        fit: StackFit.expand,
        children: [
          Container(
            color: colors.surfaceContainerLow,
            child: Center(
              child: Icon(Icons.movie_outlined, size: 40, color: colors.inkSubtle),
            ),
          ),
          Center(
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.play_arrow, color: Colors.white, size: 28),
            ),
          ),
        ],
      );
    }

    if (_isLoading) {
      return Container(
        key: ValueKey('loading_${entry.id}'),
        color: colors.surfaceContainerLow,
        child: Center(
          child: Icon(Icons.image_outlined, size: 40, color: colors.inkSubtle),
        ),
      );
    }

    return Container(
      key: ValueKey('error_${entry.id}'),
      color: colors.surfaceContainerLow,
      child: Center(
        child: Icon(Icons.broken_image_outlined, size: 40, color: colors.inkSubtle),
      ),
    );
  }
}
