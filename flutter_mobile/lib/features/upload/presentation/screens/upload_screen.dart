/// UploadScreen — Add a new entry (photo or video) or bulk-import to the active diary album.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:image_picker/image_picker.dart';
import 'package:go_router/go_router.dart';

import 'package:flutter_mobile/core/models/album.dart';
import 'package:flutter_mobile/core/models/entry_details.dart';
import 'package:flutter_mobile/core/providers.dart';
import 'package:flutter_mobile/core/theme/index.dart';
import 'package:flutter_mobile/features/upload/presentation/widgets/bulk_import_progress_sheet.dart';
import 'package:flutter_mobile/shared/widgets/clay_card.dart';
import 'package:flutter_mobile/shared/widgets/washi_tape.dart';

class UploadScreen extends ConsumerStatefulWidget {
  const UploadScreen({super.key});

  @override
  ConsumerState<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends ConsumerState<UploadScreen> {
  final _captionController = TextEditingController();
  final _storyController = TextEditingController();
  final _picker = ImagePicker();

  XFile? _pickedFile;
  bool _isVideo = false;
  bool _saving = false;
  bool _detailsExpanded = false;
  DateTime? _selectedDate;

  @override
  void dispose() {
    _captionController.dispose();
    _storyController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
    );
    if (file == null) return;
    setState(() {
      _pickedFile = file;
      _isVideo = false;
    });
  }

  Future<void> _capturePhoto() async {
    final file = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 90,
    );
    if (file == null) return;
    setState(() {
      _pickedFile = file;
      _isVideo = false;
    });
  }

  Future<void> _pickVideo() async {
    final file = await _picker.pickVideo(
      source: ImageSource.gallery,
      maxDuration: const Duration(minutes: 5),
    );
    if (file == null) return;
    setState(() {
      _pickedFile = file;
      _isVideo = true;
    });
  }

  Future<void> _pickMultipleMedia() async {
    final files = await _picker.pickMultipleMedia();
    if (files.isEmpty) return;

    var albumId = ref.read(activeAlbumProvider);
    if (albumId == null) {
      final albums = ref.read(albumsProvider).valueOrNull ?? [];
      if (albums.isNotEmpty) {
        albumId = albums.first.id;
        ref.read(activeAlbumProvider.notifier).set(albumId);
      }
    }

    if (albumId == null) {
      if (!mounted) return;
      _showMessage('Create or pick an album first');
      return;
    }

    if (!mounted) return;
    final fileList = files.map((f) => File(f.path)).toList();
    await BulkImportProgressSheet.show(
      context,
      albumId: albumId,
      files: fileList,
    );
  }

  Future<void> _pickDate(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  Future<void> _submit() async {
    final file = _pickedFile;
    var albumId = ref.read(activeAlbumProvider);
    if (albumId == null) {
      final albums = ref.read(albumsProvider).valueOrNull ?? [];
      if (albums.isNotEmpty) {
        albumId = albums.first.id;
        ref.read(activeAlbumProvider.notifier).set(albumId);
      }
    }
    if (file == null) {
      _showMessage('Choose a photo or video first');
      return;
    }
    if (albumId == null) {
      _showMessage('Create or pick an album first');
      return;
    }

    setState(() => _saving = true);
    try {
      final repo = ref.read(entryRepositoryProvider);
      final details = EntryDetails(
        date: _selectedDate,
        caption: _captionController.text.trim().isEmpty ? null : _captionController.text.trim(),
        story: _storyController.text.trim().isEmpty ? null : _storyController.text.trim(),
      );

      await repo.addEntry(
        albumId: albumId,
        file: File(file.path),
        details: details,
        needsDetails: false,
      );

      if (!mounted) return;
      _showMessage('Saved to your diary');
      context.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showMessage('Could not save entry: $e');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    final colors = context.kiokuColors;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: colors.accentDark,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _pickTargetAlbum(BuildContext context, List<Album> albums) {
    if (albums.isEmpty) return;
    final colors = context.kiokuColors;
    final typography = Theme.of(context).textTheme;
    final currentActiveId = ref.read(activeAlbumProvider);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.radiusCard)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppTheme.spacingMd),
              child: Text(
                'Choose Destination Album',
                style: typography.headlineSmall?.copyWith(color: colors.ink),
              ),
            ),
            ...albums.map((album) {
              final selected = album.id == currentActiveId;
              final rowColors = colors.withAlbumTint(album.id);
              return ListTile(
                leading: Icon(
                  selected ? Icons.folder_special : Icons.folder_outlined,
                  color: selected ? rowColors.primaryDark : colors.inkMuted,
                ),
                title: Text(
                  album.title,
                  style: typography.bodyMedium?.copyWith(
                    color: colors.ink,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
                trailing: selected
                    ? Icon(Icons.check_circle, color: rowColors.primaryDark, size: 20)
                    : null,
                onTap: () {
                  ref.read(activeAlbumProvider.notifier).set(album.id);
                  Navigator.of(sheetCtx).pop();
                },
              );
            }),
            const SizedBox(height: AppTheme.spacingMd),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.kiokuColors;
    final typography = Theme.of(context).textTheme;
    final albumsAsync = ref.watch(albumsProvider);
    final activeAlbumId = ref.watch(activeAlbumProvider);
    final albums = albumsAsync.value ?? <Album>[];
    final targetAlbum = albums.where((a) => a.id == activeAlbumId).firstOrNull;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: colors.ink,
        elevation: 0,
        title: Text(
          'Add Entry',
          style: typography.headlineSmall?.copyWith(
            fontSize: 20,
            color: colors.accentDark,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (_saving)
              LinearProgressIndicator(
                backgroundColor: colors.surfaceContainerLow,
                color: colors.primary,
                minHeight: 3,
              ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppTheme.spacingMd),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Media Dropzone / Preview
                    ClayCard(
                      variant: ClayVariant.defaultCard,
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          WashiTape(variant: WashiVariant.peach, angle: -2.5, width: 60)
                              .animate().fadeIn(delay: 100.ms, duration: 300.ms),
                          const SizedBox(height: AppTheme.spacingSm),
                          InkWell(
                            onTap: _pickImage,
                            borderRadius: BorderRadius.circular(AppTheme.radiusPhoto),
                            child: Container(
                              height: 220,
                              width: double.infinity,
                              clipBehavior: Clip.antiAlias,
                              decoration: BoxDecoration(
                                color: colors.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(AppTheme.radiusPhoto),
                              ),
                              child: _pickedFile == null
                                  ? _buildDropzone(colors, typography)
                                  : _isVideo
                                      ? Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            Container(
                                              color: colors.surfaceContainer,
                                              child: Center(
                                                child: Icon(Icons.movie_outlined,
                                                    size: 56, color: colors.inkMuted),
                                              ),
                                            ),
                                            Align(
                                              alignment: Alignment.center,
                                              child: Container(
                                                padding: const EdgeInsets.all(12),
                                                decoration: BoxDecoration(
                                                  color: Colors.black.withValues(alpha: 0.55),
                                                  shape: BoxShape.circle,
                                                ),
                                                child: const Icon(Icons.play_arrow,
                                                    color: Colors.white, size: 36),
                                              ),
                                            ),
                                          ],
                                        )
                                      : Image.file(
                                          File(_pickedFile!.path),
                                          fit: BoxFit.cover,
                                        ),
                            ),
                          ),
                          const SizedBox(height: AppTheme.spacingSm),
                          Text(
                            _pickLabel(),
                            style: typography.bodySmall?.copyWith(color: colors.inkMuted),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ).animate().fadeIn(duration: 300.ms),

                    const SizedBox(height: AppTheme.spacingMd),

                    // Single Pick Buttons
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _pickImage,
                            icon: Icon(Icons.photo_library_outlined, size: 17, color: colors.ink),
                            label: Text('From Library',
                                style: typography.bodyMedium?.copyWith(fontSize: 12, color: colors.ink)),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(AppTheme.radiusCard)),
                              side: BorderSide(color: colors.divider),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppTheme.spacingSm),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _capturePhoto,
                            icon: Icon(Icons.camera_alt_outlined, size: 17, color: colors.ink),
                            label: Text('Take Photo',
                                style: typography.bodyMedium?.copyWith(fontSize: 12, color: colors.ink)),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(AppTheme.radiusCard)),
                              side: BorderSide(color: colors.divider),
                            ),
                          ),
                        ),
                      ],
                    ).animate().fadeIn(delay: 100.ms, duration: 300.ms),

                    const SizedBox(height: AppTheme.spacingSm),

                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _pickVideo,
                            icon: Icon(Icons.videocam_outlined, size: 17, color: colors.ink),
                            label: Text('Choose Video',
                                style: typography.bodyMedium?.copyWith(fontSize: 12, color: colors.ink)),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(AppTheme.radiusCard)),
                              side: BorderSide(color: colors.divider),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppTheme.spacingSm),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _pickMultipleMedia,
                            icon: Icon(Icons.photo_library, size: 17, color: colors.primaryDark),
                            label: Text('Add Many',
                                style: typography.bodyMedium?.copyWith(
                                  fontSize: 12,
                                  color: colors.primaryDark,
                                  fontWeight: FontWeight.w600,
                                )),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(AppTheme.radiusCard)),
                              side: BorderSide(color: colors.primaryDark.withValues(alpha: 0.5)),
                            ),
                          ),
                        ),
                      ],
                    ).animate().fadeIn(delay: 150.ms, duration: 300.ms),

                    const SizedBox(height: AppTheme.spacingMd),

                    // Target Album Picker
                    InkWell(
                      onTap: () => _pickTargetAlbum(context, albums),
                      borderRadius: BorderRadius.circular(AppTheme.radiusCard),
                      child: ClayCard(
                        variant: ClayVariant.defaultCard,
                        padding: const EdgeInsets.all(AppTheme.spacingMd),
                        child: Row(
                          children: [
                            Icon(Icons.folder_open_outlined, size: 18, color: colors.primary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Destination Album',
                                    style: typography.bodySmall?.copyWith(color: colors.inkMuted, fontSize: 11),
                                  ),
                                  Text(
                                    targetAlbum?.title ?? 'Select an album',
                                    style: typography.bodyMedium?.copyWith(
                                      color: colors.ink,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              'Change',
                              style: typography.bodySmall?.copyWith(
                                color: colors.primaryDark,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(Icons.arrow_drop_down, color: colors.primaryDark, size: 20),
                          ],
                        ),
                      ),
                    ).animate().fadeIn(delay: 180.ms, duration: 300.ms),

                    const SizedBox(height: AppTheme.spacingMd),

                    // Collapsible "Add details" section
                    ClayCard(
                      variant: ClayVariant.defaultCard,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          InkWell(
                            onTap: () => setState(() => _detailsExpanded = !_detailsExpanded),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Row(
                                children: [
                                  Icon(
                                    _detailsExpanded ? Icons.expand_less : Icons.expand_more,
                                    color: colors.primaryDark,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Add details (optional)',
                                    style: typography.bodyMedium?.copyWith(
                                      color: colors.ink,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const Spacer(),
                                  if (!_detailsExpanded && (_selectedDate != null || _captionController.text.isNotEmpty))
                                    Text(
                                      'Added',
                                      style: typography.bodySmall?.copyWith(
                                        color: colors.primaryDark,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          if (_detailsExpanded) ...[
                            const Divider(height: 16),
                            // Date Picker
                            Row(
                              children: [
                                Icon(Icons.calendar_today_outlined, size: 18, color: colors.primary),
                                const SizedBox(width: 8),
                                Text(
                                  _selectedDate != null
                                      ? '${_selectedDate!.year}-${_selectedDate!.month.toString().padLeft(2, '0')}-${_selectedDate!.day.toString().padLeft(2, '0')}'
                                      : 'Date: Auto (photo date)',
                                  style: typography.bodyMedium?.copyWith(
                                    color: colors.ink,
                                    fontWeight: _selectedDate != null ? FontWeight.w600 : FontWeight.w400,
                                  ),
                                ),
                                const Spacer(),
                                if (_selectedDate != null)
                                  IconButton(
                                    icon: Icon(Icons.clear, size: 18, color: colors.inkMuted),
                                    onPressed: () => setState(() => _selectedDate = null),
                                    tooltip: 'Clear date',
                                  ),
                                TextButton(
                                  onPressed: () => _pickDate(context),
                                  child: Text(
                                    _selectedDate == null ? 'Set Date' : 'Change',
                                    style: typography.bodySmall?.copyWith(
                                      color: colors.primaryDark,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: 16),
                            // Caption
                            Text(
                              'Caption (up to 500 characters)',
                              style: typography.bodySmall?.copyWith(color: colors.inkMuted, fontSize: 11),
                            ),
                            TextField(
                              controller: _captionController,
                              maxLines: 2,
                              maxLength: 500,
                              decoration: InputDecoration(
                                hintText: 'Add a short caption...',
                                hintStyle: typography.bodyMedium?.copyWith(color: colors.inkSubtle),
                                border: InputBorder.none,
                              ),
                              style: typography.bodyMedium?.copyWith(color: colors.ink),
                            ),
                            const Divider(height: 16),
                            // Story
                            Text(
                              'Story (optional thoughts, notes, reflections)',
                              style: typography.bodySmall?.copyWith(color: colors.inkMuted, fontSize: 11),
                            ),
                            TextField(
                              controller: _storyController,
                              maxLines: 4,
                              maxLength: 20000,
                              decoration: InputDecoration(
                                hintText: 'Write the story behind this memory...',
                                hintStyle: typography.bodyMedium?.copyWith(color: colors.inkSubtle),
                                border: InputBorder.none,
                              ),
                              style: typography.bodyMedium?.copyWith(color: colors.ink),
                            ),
                            const SizedBox(height: 8),
                          ],
                        ],
                      ),
                    ).animate().fadeIn(delay: 200.ms, duration: 300.ms),

                    const SizedBox(height: AppTheme.spacingLg),

                    // Submit button — enabled as soon as media is chosen!
                    SizedBox(
                      width: double.infinity,
                      child: ClayButton(
                        label: _saving ? 'Saving to diary...' : 'Save Entry',
                        icon: const Icon(Icons.bookmark_border, size: 18),
                        variant: ClayButtonVariant.primary,
                        loading: _saving,
                        disabled: _pickedFile == null || _saving,
                        onPressed: _submit,
                      ),
                    ).animate().fadeIn(delay: 250.ms, duration: 300.ms),

                    const SizedBox(height: AppTheme.spacingXxl),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _pickLabel() {
    if (_pickedFile == null) return 'Tap to choose from library';
    return _isVideo ? 'Video ready to save' : 'Photo ready to save';
  }

  Widget _buildDropzone(AppColors colors, TextTheme typography) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(AppTheme.radiusPill),
              boxShadow: [
                BoxShadow(
                  color: colors.shadow,
                  offset: const Offset(0, 2),
                  blurRadius: 4,
                  spreadRadius: 0,
                ),
              ],
            ),
            child: Icon(Icons.camera_alt_outlined, size: 24, color: colors.ink),
          ),
          const SizedBox(height: AppTheme.spacingXs),
          Text(
            'Choose a photo or video',
            style: typography.headlineSmall?.copyWith(
                fontSize: 18, color: colors.ink),
          ),
          const SizedBox(height: 8),
          Text(
            'Film scans, instant photos, or brief everyday scenes',
            style: typography.bodySmall?.copyWith(color: colors.inkMuted),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
