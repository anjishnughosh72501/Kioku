import 'package:flutter/material.dart';
import 'package:flutter_mobile/core/services/local_settings_service.dart';
import 'package:flutter_mobile/core/theme/index.dart';
import 'package:flutter_mobile/shared/widgets/clay_card.dart';

class UsernameDialog extends StatefulWidget {
  const UsernameDialog({super.key, this.isDismissible = true});

  final bool isDismissible;
  static bool _isShowing = false;

  static const String prefKey = 'kioku_username';
  static const String promptedKey = 'kioku_username_prompted';

  static Future<void> showIfNeeded(BuildContext context) async {
    if (_isShowing) return;
    try {
      final settings = LocalSettingsService.instance;
      final alreadyPrompted = await settings.getBool(promptedKey) ?? false;
      if (alreadyPrompted) return;

      final saved = await settings.getString(prefKey);
      if (saved != null && saved.trim().isNotEmpty) {
        await settings.setBool(promptedKey, true);
        return;
      }
    } catch (_) {}

    if (!context.mounted) return;

    _isShowing = true;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (context) => const UsernameDialog(isDismissible: true),
      );
    } finally {
      _isShowing = false;
    }
  }

  static Future<void> showEdit(BuildContext context) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (context) => const UsernameDialog(isDismissible: true),
    );
  }

  @override
  State<UsernameDialog> createState() => _UsernameDialogState();
}

class _UsernameDialogState extends State<UsernameDialog> {
  final _controller = TextEditingController();
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    LocalSettingsService.instance.getString(UsernameDialog.prefKey).then((saved) {
      if (mounted && saved != null && saved.isNotEmpty) {
        _controller.text = saved;
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit([String? name]) async {
    setState(() => _submitting = true);
    final chosenName = (name ?? _controller.text).trim();
    try {
      final settings = LocalSettingsService.instance;
      if (chosenName.isNotEmpty) {
        await settings.setString(UsernameDialog.prefKey, chosenName);
      }
      await settings.setBool(UsernameDialog.promptedKey, true);
      await settings.setBool('first_startup_completed', true);
    } catch (_) {}

    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.kiokuColors;
    final typography = Theme.of(context).textTheme;

    return PopScope(
      canPop: widget.isDismissible,
      child: Dialog(
        backgroundColor: colors.surfaceContainer,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spacingLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.menu_book_rounded, size: 28, color: colors.primary),
                ),
              ),
              const SizedBox(height: AppTheme.spacingMd),
              Text(
                'What should we call you?',
                textAlign: TextAlign.center,
                style: typography.headlineSmall?.copyWith(
                  color: colors.ink,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Used for your personal diary greeting on this device.',
                textAlign: TextAlign.center,
                style: typography.bodySmall?.copyWith(
                  color: colors.inkMuted,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: AppTheme.spacingLg),
              TextField(
                controller: _controller,
                autofocus: false,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Your Name (optional)',
                  hintText: 'e.g. Maya or Alex',
                  prefixIcon: Icon(Icons.person_outline_rounded, color: colors.primary),
                ),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: AppTheme.spacingLg),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => _submit(''),
                      child: Text(
                        'Skip',
                        style: typography.bodyMedium?.copyWith(color: colors.inkMuted),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: ClayButton(
                      label: _submitting ? 'Saving...' : 'Save',
                      variant: ClayButtonVariant.primary,
                      onPressed: _submitting ? () {} : () => _submit(),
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
