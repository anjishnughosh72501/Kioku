/// RecoverySetupScreen — shows the new vault's 24-word recovery phrase
/// during onboarding and requires confirming selected words before continuing.
library;

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:flutter_mobile/core/crypto/key_store.dart';
import 'package:flutter_mobile/core/services/error_reporter.dart';
import 'package:flutter_mobile/core/services/local_settings_service.dart';
import 'package:flutter_mobile/core/theme/index.dart';
import 'package:flutter_mobile/shared/widgets/clay_card.dart';

class RecoverySetupScreen extends ConsumerStatefulWidget {
  const RecoverySetupScreen({
    super.key,
    this.confirmIndices,
    this.onCompleted,
  });

  /// Optional fixed 0-based word indices to confirm (useful for deterministic tests).
  final List<int>? confirmIndices;

  /// Optional callback invoked when confirmation succeeds (defaults to marking onboarding done & going home).
  final VoidCallback? onCompleted;

  @override
  ConsumerState<RecoverySetupScreen> createState() =>
      _RecoverySetupScreenState();
}

class _RecoverySetupScreenState extends ConsumerState<RecoverySetupScreen> {
  List<String> _words = const [];
  late final List<int> _confirmIndices;
  late final List<TextEditingController> _confirmControllers;
  bool _loading = true;
  bool _confirmStep = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _confirmIndices = widget.confirmIndices ?? _pickRandomIndices();
    _confirmControllers = List.generate(
      _confirmIndices.length,
      (_) => TextEditingController(),
    );
    _loadPhrase();
  }

  static List<int> _pickRandomIndices() {
    final rng = Random.secure();
    final picked = <int>{};
    while (picked.length < 3) {
      picked.add(rng.nextInt(24));
    }
    final list = picked.toList()..sort();
    return list;
  }

  Future<void> _loadPhrase() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      await KeyStore.instance.initialize();
      final phrase = await KeyStore.instance.getRecoveryPhrase();
      final words = phrase
          .trim()
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .toList();
      if (!mounted) return;
      setState(() {
        _words = words;
        _loading = false;
        if (words.length != 24) {
          _error = 'Could not load 24-word recovery phrase.';
        }
      });
    } catch (e, st) {
      ErrorReporter.instance.recordError(
        e.toString(),
        st,
        context: 'RecoverySetupScreen._loadPhrase',
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not initialize vault recovery phrase: $e';
      });
    }
  }

  @override
  void dispose() {
    for (final c in _confirmControllers) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _copyPhrase() async {
    if (_words.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: _words.join(' ')));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Recovery phrase copied. Write it down offline and clear your clipboard.',
        ),
      ),
    );
  }

  Future<void> _verifyAndFinish() async {
    if (_words.length != 24) return;
    for (int i = 0; i < _confirmIndices.length; i++) {
      final idx = _confirmIndices[i];
      final expected = _words[idx].trim().toLowerCase();
      final actual = _confirmControllers[i].text.trim().toLowerCase();
      if (actual != expected) {
        setState(() {
          _error =
              'Word #${idx + 1} does not match. Please double-check your backup.';
        });
        return;
      }
    }

    if (widget.onCompleted != null) {
      widget.onCompleted!();
      return;
    }

    await LocalSettingsService.instance.setBool('kioku_onboarding_done', true);
    await LocalSettingsService.instance.setBool('first_startup_completed', true);
    if (mounted) {
      context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.kiokuColors;
    final typography = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: colors.ink,
        title: Text(
          _confirmStep ? 'Confirm Recovery Phrase' : 'Save Your Recovery Phrase',
          style: typography.titleMedium?.copyWith(
            color: colors.ink,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(AppTheme.spacingLg),
                child: _confirmStep
                    ? _buildConfirmStep(colors, typography)
                    : _buildDisplayStep(colors, typography),
              ),
      ),
    );
  }

  Widget _buildDisplayStep(AppColors colors, TextTheme typography) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Write down these 24 words in order. They are the only way to recover your encrypted diary if you lose or wipe this device.',
          style: typography.bodyMedium?.copyWith(color: colors.inkMuted),
        ),
        const SizedBox(height: AppTheme.spacingMd),
        if (_error != null) ...[
          Text(_error!, style: TextStyle(color: colors.danger)),
          const SizedBox(height: AppTheme.spacingSm),
          if (_words.length != 24)
            ClayButton(
              label: 'Retry',
              icon: const Icon(Icons.refresh_rounded, size: 18),
              variant: ClayButtonVariant.secondary,
              onPressed: _loadPhrase,
            ),
          const SizedBox(height: AppTheme.spacingMd),
        ],
        ClayCard(
          child: GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _words.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 3.4,
              crossAxisSpacing: 10,
              mainAxisSpacing: 8,
            ),
            itemBuilder: (context, index) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Text(
                      '${index + 1}.',
                      style: typography.bodySmall?.copyWith(
                        color: colors.inkMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _words[index],
                        overflow: TextOverflow.ellipsis,
                        style: typography.bodyMedium?.copyWith(
                          color: colors.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: AppTheme.spacingMd),
        ClayButton(
          label: 'Copy Phrase',
          icon: const Icon(Icons.copy_rounded, size: 18),
          variant: ClayButtonVariant.secondary,
          onPressed: _copyPhrase,
        ),
        const SizedBox(height: AppTheme.spacingSm),
        ClayButton(
          label: 'I Saved My Phrase — Confirm Words',
          onPressed: _words.length == 24
              ? () => setState(() {
                    _error = null;
                    _confirmStep = true;
                  })
              : null,
        ),
      ],
    );
  }

  Widget _buildConfirmStep(AppColors colors, TextTheme typography) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'To make sure your backup is accurate, enter the requested words from your 24-word recovery phrase.',
          style: typography.bodyMedium?.copyWith(color: colors.inkMuted),
        ),
        const SizedBox(height: AppTheme.spacingMd),
        ClayCard(
          child: Column(
            children: [
              for (int i = 0; i < _confirmIndices.length; i++) ...[
                TextField(
                  controller: _confirmControllers[i],
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: i < _confirmIndices.length - 1
                      ? TextInputAction.next
                      : TextInputAction.done,
                  decoration: InputDecoration(
                    labelText: 'Word #${_confirmIndices[i] + 1}',
                    hintText: 'Enter word #${_confirmIndices[i] + 1}',
                  ),
                ),
                if (i < _confirmIndices.length - 1)
                  const SizedBox(height: AppTheme.spacingMd),
              ],
            ],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: AppTheme.spacingMd),
          Text(
            _error!,
            style: TextStyle(color: colors.danger, fontSize: 13),
          ),
        ],
        const SizedBox(height: AppTheme.spacingLg),
        ClayButton(
          label: 'Confirm & Continue',
          onPressed: _verifyAndFinish,
        ),
        const SizedBox(height: AppTheme.spacingSm),
        TextButton(
          onPressed: () => setState(() {
            _error = null;
            _confirmStep = false;
          }),
          child: Text(
            'Back to Recovery Phrase',
            style: TextStyle(color: colors.inkMuted),
          ),
        ),
      ],
    );
  }
}
