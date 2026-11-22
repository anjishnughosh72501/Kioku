/// FillInDetailsScreen — Full-screen pager over entries that need details (needs_details = 1)
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:flutter_mobile/core/models/diary_entry.dart';
import 'package:flutter_mobile/core/models/entry_details.dart';
import 'package:flutter_mobile/core/providers.dart';
import 'package:flutter_mobile/core/theme/index.dart';
import 'package:flutter_mobile/shared/widgets/clay_card.dart';
import 'package:flutter_mobile/shared/widgets/diary_thumb.dart';
import 'package:flutter_mobile/shared/widgets/washi_tape.dart';

class FillInDetailsScreen extends ConsumerStatefulWidget {
  const FillInDetailsScreen({super.key, this.albumId});

  final String? albumId;

  @override
  ConsumerState<FillInDetailsScreen> createState() => _FillInDetailsScreenState();
}

class _FillInDetailsScreenState extends ConsumerState<FillInDetailsScreen> {
  final PageController _pageController = PageController();
  int _currentIndex = 0;

  DateTime? _selectedDate;
  final TextEditingController _captionController = TextEditingController();
  final TextEditingController _storyController = TextEditingController();

  @override
  void dispose() {
    _pageController.dispose();
    _captionController.dispose();
    _storyController.dispose();
    super.dispose();
  }

  void _loadEntryFields(DiaryEntry entry) {
    _selectedDate = entry.effectiveDate;
    _captionController.text = entry.caption ?? '';
    _storyController.text = entry.story ?? '';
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

  Future<void> _saveCurrent(DiaryEntry entry, int totalCount) async {
    final repo = ref.read(entryRepositoryProvider);
    final details = EntryDetails(
      date: _selectedDate,
      caption: _captionController.text.trim().isEmpty ? null : _captionController.text.trim(),
      story: _storyController.text.trim().isEmpty ? null : _storyController.text.trim(),
    );
    await repo.updateDetails(entry.id, details);

    if (_currentIndex < totalCount - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
      );
    } else {
      if (mounted) context.pop();
    }
  }

  Future<void> _skipCurrent(DiaryEntry entry, int totalCount) async {
    final repo = ref.read(entryRepositoryProvider);
    await repo.markDetailsDone(entry.id);

    if (_currentIndex < totalCount - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
      );
    } else {
      if (mounted) context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.kiokuColors;
    final typography = Theme.of(context).textTheme;
    final entriesAsync = ref.watch(needsDetailsEntriesProvider(widget.albumId));

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: colors.ink,
        elevation: 0,
        title: Text(
          'Fill in Details',
          style: typography.headlineSmall?.copyWith(fontSize: 19, color: colors.accentDark),
        ),
        actions: [
          TextButton(
            onPressed: () => context.pop(),
            child: Text(
              'Done',
              style: typography.bodyMedium?.copyWith(
                color: colors.primaryDark,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      body: entriesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Text('Error loading entries: $err', style: TextStyle(color: colors.inkMuted)),
        ),
        data: (entries) {
          if (entries.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(AppTheme.spacingXl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle_outline, size: 64, color: colors.primary),
                    const SizedBox(height: AppTheme.spacingMd),
                    Text(
                      'All caught up!',
                      style: typography.headlineSmall?.copyWith(color: colors.ink),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Every entry in this album has its details filled in.',
                      style: typography.bodyMedium?.copyWith(color: colors.inkMuted),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppTheme.spacingLg),
                    ClayButton(
                      label: 'Back to Diary',
                      variant: ClayButtonVariant.primary,
                      onPressed: () => context.pop(),
                    ),
                  ],
                ),
              ),
            );
          }

          if (_currentIndex >= entries.length) {
            _currentIndex = entries.length - 1;
          }

          return Column(
            children: [
              // Step indicator
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacingMd),
                child: Row(
                  children: [
                    Text(
                      'Entry ${_currentIndex + 1} of ${entries.length}',
                      style: typography.bodySmall?.copyWith(color: colors.inkMuted),
                    ),
                    const Spacer(),
                    WashiTape(variant: WashiVariant.sage, angle: 1.5, width: 44),
                  ],
                ),
              ),
              const SizedBox(height: AppTheme.spacingSm),

              // Pager
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  physics: const NeverScrollableScrollPhysics(), // Controlled via buttons
                  itemCount: entries.length,
                  onPageChanged: (idx) {
                    setState(() {
                      _currentIndex = idx;
                      _loadEntryFields(entries[idx]);
                    });
                  },
                  itemBuilder: (ctx, idx) {
                    final entry = entries[idx];
                    return SingleChildScrollView(
                      padding: const EdgeInsets.all(AppTheme.spacingMd),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Media Preview Card
                          ClayCard(
                            variant: ClayVariant.defaultCard,
                            padding: const EdgeInsets.all(12),
                            child: AspectRatio(
                              aspectRatio: 16 / 10,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(AppTheme.radiusPhoto),
                                child: DiaryThumb(entry: entry, fit: BoxFit.cover),
                              ),
                            ),
                          ),
                          const SizedBox(height: AppTheme.spacingMd),

                          // Details Card
                          ClayCard(
                            variant: ClayVariant.defaultCard,
                            padding: const EdgeInsets.all(AppTheme.spacingMd),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Date Picker row
                                Row(
                                  children: [
                                    Icon(Icons.calendar_today_outlined, size: 18, color: colors.primary),
                                    const SizedBox(width: 8),
                                    Text(
                                      _selectedDate != null
                                          ? '${_selectedDate!.year}-${_selectedDate!.month.toString().padLeft(2, '0')}-${_selectedDate!.day.toString().padLeft(2, '0')}'
                                          : 'No date set (optional)',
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
                                const Divider(height: 24),

                                // Caption field
                                Text(
                                  'Caption (optional)',
                                  style: typography.bodySmall?.copyWith(color: colors.inkMuted, fontSize: 11),
                                ),
                                const SizedBox(height: 4),
                                TextField(
                                  controller: _captionController,
                                  maxLength: 500,
                                  maxLines: 2,
                                  decoration: InputDecoration(
                                    hintText: 'Short headline or note...',
                                    hintStyle: typography.bodyMedium?.copyWith(color: colors.inkSubtle),
                                    border: InputBorder.none,
                                  ),
                                  style: typography.bodyMedium?.copyWith(color: colors.ink),
                                ),
                                const Divider(height: 24),

                                // Story field
                                Text(
                                  'Story (optional)',
                                  style: typography.bodySmall?.copyWith(color: colors.inkMuted, fontSize: 11),
                                ),
                                const SizedBox(height: 4),
                                TextField(
                                  controller: _storyController,
                                  maxLength: 20000,
                                  maxLines: 5,
                                  decoration: InputDecoration(
                                    hintText: 'Write about this memory...',
                                    hintStyle: typography.bodyMedium?.copyWith(color: colors.inkSubtle),
                                    border: InputBorder.none,
                                  ),
                                  style: typography.bodyMedium?.copyWith(color: colors.ink),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppTheme.spacingLg),

                          // Action Buttons
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => _skipCurrent(entry, entries.length),
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(vertical: 14),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(AppTheme.radiusCard),
                                    ),
                                    side: BorderSide(color: colors.divider),
                                  ),
                                  child: Text('Skip', style: typography.bodyMedium?.copyWith(color: colors.ink)),
                                ),
                              ),
                              const SizedBox(width: AppTheme.spacingMd),
                              Expanded(
                                flex: 2,
                                child: ClayButton(
                                  label: idx < entries.length - 1 ? 'Save & Next' : 'Save & Finish',
                                  variant: ClayButtonVariant.primary,
                                  icon: const Icon(Icons.check, size: 18),
                                  onPressed: () => _saveCurrent(entry, entries.length),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppTheme.spacingXl),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
