/// RecoveryPhraseRevealScreen — reveals the 24-word recovery phrase after authentication.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_mobile/core/crypto/key_store.dart';
import 'package:flutter_mobile/core/services/app_lock_service.dart';
import 'package:flutter_mobile/core/theme/index.dart';
import 'package:flutter_mobile/shared/widgets/clay_card.dart';

class RecoveryPhraseRevealScreen extends ConsumerStatefulWidget {
  const RecoveryPhraseRevealScreen({super.key});

  @override
  ConsumerState<RecoveryPhraseRevealScreen> createState() =>
      _RecoveryPhraseRevealScreenState();
}

class _RecoveryPhraseRevealScreenState
    extends ConsumerState<RecoveryPhraseRevealScreen> {
  final _pinController = TextEditingController();
  bool _authenticated = false;
  bool _loading = false;
  String? _error;
  List<String> _words = const [];

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _verifyPinAndReveal() async {
    final pin = _pinController.text.trim();
    if (pin.length < 4) {
      setState(() => _error = 'Enter your 4 to 6-digit PIN.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    final lockService = AppLockService.instance;
    if (lockService.isLockedOut) {
      setState(() {
        _loading = false;
        _error =
            'Too many failed attempts. Try again in ${lockService.lockoutRemainingSeconds}s.';
      });
      return;
    }

    final ok = await lockService.verifyPin(pin);
    if (!mounted) return;

    if (!ok) {
      setState(() {
        _loading = false;
        _error = lockService.isLockedOut
            ? 'Too many failed attempts. Locked for ${lockService.lockoutRemainingSeconds}s.'
            : 'Incorrect PIN. Please try again.';
      });
      return;
    }

    await _loadPhrase();
  }

  Future<void> _loadPhrase() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final phrase = await KeyStore.instance.getRecoveryPhrase();
      final words = phrase
          .trim()
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .toList();

      if (!mounted) return;
      if (words.length != 24) {
        setState(() {
          _loading = false;
          _error = 'Recovery phrase is unavailable for this vault.';
        });
        return;
      }

      setState(() {
        _words = words;
        _authenticated = true;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load recovery phrase.';
      });
    }
  }

  Future<void> _copyPhrase() async {
    if (_words.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: _words.join(' ')));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Recovery phrase copied. Store it offline and clear your clipboard.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.kiokuColors;
    final typography = Theme.of(context).textTheme;
    final lockEnabled = AppLockService.instance.isEnabled;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: colors.ink,
        title: Text(
          'Recovery Phrase',
          style: typography.titleMedium?.copyWith(
            color: colors.ink,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppTheme.spacingLg),
          child: _authenticated
              ? _buildPhraseView(colors, typography)
              : _buildAuthGate(colors, typography, lockEnabled),
        ),
      ),
    );
  }

  Widget _buildAuthGate(
    AppColors colors,
    TextTheme typography,
    bool lockEnabled,
  ) {
    return ClayCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(Icons.shield_outlined, size: 44, color: colors.primary),
          const SizedBox(height: AppTheme.spacingMd),
          Text(
            lockEnabled ? 'Authenticate to View' : 'Privacy Check',
            textAlign: TextAlign.center,
            style: typography.headlineSmall?.copyWith(
              color: colors.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppTheme.spacingSm),
          Text(
            lockEnabled
                ? 'Enter your App Lock PIN to reveal your 24-word recovery phrase.'
                : 'Anyone who sees these 24 words can access your encrypted vault. Make sure no one else is looking.',
            textAlign: TextAlign.center,
            style: typography.bodyMedium?.copyWith(color: colors.inkMuted),
          ),
          const SizedBox(height: AppTheme.spacingLg),
          if (lockEnabled) ...[
            TextField(
              controller: _pinController,
              keyboardType: TextInputType.number,
              obscureText: true,
              maxLength: 6,
              decoration: InputDecoration(
                labelText: 'App Lock PIN',
                hintText: 'Enter PIN',
                errorText: _error,
              ),
              onSubmitted: (_) => _loading ? null : _verifyPinAndReveal(),
            ),
            const SizedBox(height: AppTheme.spacingMd),
            ClayButton(
              label: 'Verify & Reveal',
              loading: _loading,
              onPressed: _verifyPinAndReveal,
            ),
          ] else ...[
            if (_error != null) ...[
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.danger, fontSize: 13),
              ),
              const SizedBox(height: AppTheme.spacingMd),
            ],
            ClayButton(
              label: 'Reveal Recovery Phrase',
              loading: _loading,
              onPressed: _loadPhrase,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPhraseView(AppColors colors, TextTheme typography) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClayCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: colors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Keep these 24 words private and offline',
                      style: typography.titleSmall?.copyWith(
                        color: colors.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Write them down in order. Kioku has no servers and cannot recover your vault without this phrase.',
                style: typography.bodySmall?.copyWith(color: colors.inkMuted),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppTheme.spacingMd),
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
      ],
    );
  }
}
