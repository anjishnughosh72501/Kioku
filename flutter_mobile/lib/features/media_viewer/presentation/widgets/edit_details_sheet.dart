/// EditDetailsSheet — Bottom sheet to edit entry details (date, caption, story)
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_mobile/core/models/diary_entry.dart';
import 'package:flutter_mobile/core/models/entry_details.dart';
import 'package:flutter_mobile/core/providers.dart';
import 'package:flutter_mobile/core/theme/index.dart';
import 'package:flutter_mobile/shared/widgets/clay_card.dart';

class EditDetailsSheet extends ConsumerStatefulWidget {
  const EditDetailsSheet({
    super.key,
    required this.entryId,
    required this.initialDetails,
    this.captionLocked = false,
    this.storyLocked = false,
  });

  final String entryId;
  final EntryDetails initialDetails;
  final bool captionLocked;
  final bool storyLocked;

  static Future<EntryDetails?> show(
    BuildContext context, {
    required String entryId,
    required EntryDetails initialDetails,
    bool captionLocked = false,
    bool storyLocked = false,
  }) {
    return showModalBottomSheet<EntryDetails>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EditDetailsSheet(
        entryId: entryId,
        initialDetails: initialDetails,
        captionLocked: captionLocked,
        storyLocked: storyLocked,
      ),
    );
  }

  static Future<EntryDetails?> showForEntry(
    BuildContext context,
    DiaryEntry entry,
  ) {
    return show(
      context,
      entryId: entry.id,
      initialDetails: EntryDetails(
        date: entry.effectiveDate,
        caption: entry.caption,
        story: entry.story,
      ),
      captionLocked: entry.captionDecryptFailed,
      storyLocked: entry.storyDecryptFailed,
    );
  }

  @override
  ConsumerState<EditDetailsSheet> createState() => _EditDetailsSheetState();
}

class _EditDetailsSheetState extends ConsumerState<EditDetailsSheet> {
  late DateTime? _selectedDate;
  late final TextEditingController _captionController;
  late final TextEditingController _storyController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selectedDate = widget.initialDetails.date;
    _captionController = TextEditingController(text: widget.initialDetails.caption ?? '');
    _storyController = TextEditingController(text: widget.initialDetails.story ?? '');
  }

  @override
  void dispose() {
    _captionController.dispose();
    _storyController.dispose();
    super.dispose();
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

  Future<void> _save() async {
    setState(() => _saving = true);
    final details = EntryDetails(
      date: _selectedDate,
      caption: _captionController.text.trim().isEmpty ? null : _captionController.text.trim(),
      story: _storyController.text.trim().isEmpty ? null : _storyController.text.trim(),
    );

    try {
      await ref.read(entryRepositoryProvider).updateDetails(widget.entryId, details);
      if (mounted) {
        Navigator.of(context).pop(details);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update details. Please try again.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.kiokuColors;
    final typography = Theme.of(context).textTheme;

    return Container(
      padding: EdgeInsets.only(
        top: 16,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.radiusCard)),
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: colors.divider,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Edit Details',
                    style: typography.headlineSmall?.copyWith(fontSize: 18, color: colors.ink),
                  ),
                  if (_saving)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
              const SizedBox(height: AppTheme.spacingMd),

              // Date Picker Row
              ClayCard(
                variant: ClayVariant.defaultCard,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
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
              ),
              const SizedBox(height: AppTheme.spacingMd),

              // Caption
              ClayCard(
                variant: ClayVariant.defaultCard,
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.captionLocked
                          ? 'Caption (locked — failed to decrypt; preserved safely)'
                          : 'Caption (optional)',
                      style: typography.bodySmall?.copyWith(
                        color: widget.captionLocked ? colors.danger : colors.inkMuted,
                        fontSize: 11,
                      ),
                    ),
                    TextField(
                      controller: _captionController,
                      enabled: !widget.captionLocked,
                      maxLength: 500,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: widget.captionLocked
                            ? 'Encrypted caption cannot be edited while locked'
                            : 'Short headline or note...',
                        hintStyle: typography.bodyMedium?.copyWith(color: colors.inkSubtle),
                        border: InputBorder.none,
                      ),
                      style: typography.bodyMedium?.copyWith(color: colors.ink),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppTheme.spacingMd),

              // Story
              ClayCard(
                variant: ClayVariant.defaultCard,
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.storyLocked
                          ? 'Story (locked — failed to decrypt; preserved safely)'
                          : 'Story (optional thoughts, reflections)',
                      style: typography.bodySmall?.copyWith(
                        color: widget.storyLocked ? colors.danger : colors.inkMuted,
                        fontSize: 11,
                      ),
                    ),
                    TextField(
                      controller: _storyController,
                      enabled: !widget.storyLocked,
                      maxLength: 20000,
                      maxLines: 5,
                      decoration: InputDecoration(
                        hintText: widget.storyLocked
                            ? 'Encrypted story cannot be edited while locked'
                            : 'Write the story behind this memory...',
                        hintStyle: typography.bodyMedium?.copyWith(color: colors.inkSubtle),
                        border: InputBorder.none,
                      ),
                      style: typography.bodyMedium?.copyWith(color: colors.ink),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppTheme.spacingLg),

              // Buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppTheme.radiusCard),
                        ),
                        side: BorderSide(color: colors.divider),
                      ),
                      child: Text('Cancel', style: typography.bodyMedium?.copyWith(color: colors.ink)),
                    ),
                  ),
                  const SizedBox(width: AppTheme.spacingMd),
                  Expanded(
                    child: ClayButton(
                      label: 'Save Details',
                      variant: ClayButtonVariant.primary,
                      icon: const Icon(Icons.check, size: 18),
                      loading: _saving,
                      disabled: _saving,
                      onPressed: _save,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
