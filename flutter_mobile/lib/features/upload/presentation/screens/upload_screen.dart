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
import 'package:flutter_mobile/shared/widgets/create_album_dialog.dart';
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
  DateTime? _selectedDate;

  @override
  void initState() {
    super.initState();
    _retrieveLostData();
  }

  Future<void> _retrieveLostData() async {
    try {
      final response = await _picker.retrieveLostData();
      if (response.isEmpty || response.file == null || !mounted) return;
      setState(() {
        _pickedFile = response.file;
        _isVideo = response.type == RetrieveType.video;
      });
    } catch (_) {}
  }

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

  Future<void> _captureVideo() async {
    final file = await _picker.pickVideo(
      source: ImageSource.camera,
      maxDuration: const Duration(minutes: 5),
    );
    if (file == null) return;
    setState(() {
      _pickedFile = file;
      _isVideo = true;
    });
  }

  Future<bool> _showCreateAlbumDialog(BuildContext context) async {
    final name = await CreateAlbumDialog.show(context);
    if (name != null && name.trim().isNotEmpty && mounted) {
      await ref.read(albumsProvider.notifier).refresh();
      return true;
    }
    return false;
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
      final created = await _showCreateAlbumDialog(context);
      if (!created || !mounted) return;
      albumId = ref.read(activeAlbumProvider);
      if (albumId == null) {
        _showMessage('Create or pick an album first');
        return;
      }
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
      final created = await _showCreateAlbumDialog(context);
      if (!created || !mounted) return;
      albumId = ref.read(activeAlbumProvider);
      if (albumId == null) {
        _showMessage('Create or pick an album first');
        return;
      }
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
      _showMessage('Could not save entry. Please try again.');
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
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacingMd, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Choose Destination Album',
                      style: typography.headlineSmall?.copyWith(color: colors.ink, fontSize: 18),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => Navigator.of(sheetCtx).pop(),
                    ),
                  ],
                ),
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.add, color: colors.primaryDark, size: 20),
                ),
                title: Text(
                  'Create New Album',
                  style: typography.bodyMedium?.copyWith(
                    color: colors.primaryDark,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () async {
                  Navigator.of(sheetCtx).pop();
                  await _showCreateAlbumDialog(context);
                },
              ),
              const Divider(height: 1),
              if (albums.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(AppTheme.spacingLg),
                  child: Text(
                    'No albums found. Tap "Create New Album" above to get started.',
                    style: typography.bodySmall?.copyWith(color: colors.inkMuted),
                    textAlign: TextAlign.center,
                  ),
                )
              else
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
                            onPressed: _captureVideo,
                            icon: Icon(Icons.video_call_outlined, size: 17, color: colors.ink),
                            label: Text('Record Video',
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
                    ).animate().fadeIn(delay: 140.ms, duration: 300.ms),

                    const SizedBox(height: AppTheme.spacingSm),

                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _pickMultipleMedia,
                        icon: Icon(Icons.photo_library, size: 18, color: colors.primaryDark),
                        label: Text('Add Multiple (Bulk Import)',
                            style: typography.bodyMedium?.copyWith(
                              fontSize: 13,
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
                    ).animate().fadeIn(delay: 180.ms, duration: 300.ms),

                    const SizedBox(height: AppTheme.spacingMd),

                    // Target Album Picker
                    ClayCard(
                      variant: ClayVariant.defaultCard,
                      padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacingMd, vertical: 12),
                      child: Row(
                        children: [
                          Icon(Icons.folder_open_outlined, size: 20, color: colors.primary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: InkWell(
                              onTap: () => _pickTargetAlbum(context, albums),
                              borderRadius: BorderRadius.circular(8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Destination Album',
                                    style: typography.bodySmall?.copyWith(color: colors.inkMuted, fontSize: 11),
                                  ),
                                  Text(
                                    targetAlbum?.title ?? (albums.isEmpty ? 'No album yet' : 'Select an album'),
                                    style: typography.bodyMedium?.copyWith(
                                      color: targetAlbum != null ? colors.ink : colors.inkMuted,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => _showCreateAlbumDialog(context),
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('New Album'),
                            style: TextButton.styleFrom(
                              foregroundColor: colors.primaryDark,
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                          ),
                          const SizedBox(width: 4),
                          OutlinedButton(
                            onPressed: () => _pickTargetAlbum(context, albums),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: colors.ink,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              side: BorderSide(color: colors.divider),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Change',
                                  style: typography.bodySmall?.copyWith(
                                    color: colors.ink,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 11,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Icon(Icons.arrow_drop_down, color: colors.ink, size: 16),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ).animate().fadeIn(delay: 180.ms, duration: 300.ms),

                    const SizedBox(height: AppTheme.spacingMd),

                    // Details section (shown on scroll, no dropdown arrow)
                    ClayCard(
                      variant: ClayVariant.defaultCard,
                      padding: const EdgeInsets.all(AppTheme.spacingMd),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.edit_note_rounded, size: 22, color: colors.primary),
                              const SizedBox(width: 8),
                              Text(
                                'Memory Details',
                                style: typography.bodyLarge?.copyWith(
                                  color: colors.ink,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: colors.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                                ),
                                child: Text(
                                  'Optional',
                                  style: typography.bodySmall?.copyWith(
                                    color: colors.inkMuted,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppTheme.spacingMd),
                          // Date Picker row
                          Row(
                            children: [
                              Icon(Icons.calendar_today_outlined, size: 18, color: colors.primary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _selectedDate != null
                                      ? '${_selectedDate!.year}-${_selectedDate!.month.toString().padLeft(2, '0')}-${_selectedDate!.day.toString().padLeft(2, '0')}'
                                      : 'Date: Auto (photo date)',
                                  style: typography.bodyMedium?.copyWith(
                                    color: colors.ink,
                                    fontWeight: _selectedDate != null ? FontWeight.w600 : FontWeight.w400,
                                  ),
                                ),
                              ),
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
