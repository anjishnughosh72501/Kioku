/// OnboardingScreen — 3-step walkthrough introducing private diary, stories, and bulk import.
library;

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';

import 'package:flutter_mobile/core/crypto/recovery_service.dart';
import 'package:flutter_mobile/core/providers.dart';
import 'package:flutter_mobile/core/services/backup_service.dart';
import 'package:flutter_mobile/core/services/local_settings_service.dart';
import 'package:flutter_mobile/core/theme/index.dart';
import 'package:flutter_mobile/shared/widgets/clay_card.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  Future<void> _completeOnboarding() async {
    if (mounted) {
      context.go('/recovery-setup');
    }
  }

  Future<void> _restoreFromBackup(AppColors colors) async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.any,
      dialogTitle: 'Select Kioku backup file',
    );
    final path = picked?.files.single.path;
    if (path == null || !mounted) return;

    final phraseController = TextEditingController();
    String? error;
    final phrase = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: colors.surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusCard),
          ),
          title: Text('Restore From Backup', style: TextStyle(color: colors.ink)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Enter the 24-word recovery phrase used to encrypt this backup.',
                style: TextStyle(color: colors.inkMuted, fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: phraseController,
                maxLines: 3,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  labelText: '24-word recovery phrase',
                  hintText: 'word1 word2 ... word24',
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text('Cancel', style: TextStyle(color: colors.inkMuted)),
            ),
            ClayButton(
              label: 'Restore',
              variant: ClayButtonVariant.primary,
              onPressed: () {
                final cleaned = phraseController.text
                    .trim()
                    .toLowerCase()
                    .replaceAll(RegExp(r'\s+'), ' ');
                if (!RecoveryService.instance.validatePhrase(cleaned)) {
                  setDialogState(() => error = 'Enter a valid 24-word BIP-39 recovery phrase.');
                  return;
                }
                Navigator.pop(dialogCtx, cleaned);
              },
            ),
          ],
        ),
      ),
    );
    phraseController.dispose();
    if (phrase == null || !mounted) return;

    final cancelToken = BackupCancelToken();
    final progressNotifier = ValueNotifier<BackupProgress>(
      const BackupProgress(
        stage: 'restoring',
        completedItems: 0,
        totalItems: 0,
        bytesProcessed: 0,
        totalBytes: 0,
      ),
    );

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          backgroundColor: colors.surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusCard),
          ),
          title: Text('Restoring Backup', style: TextStyle(color: colors.ink)),
          content: ValueListenableBuilder<BackupProgress>(
            valueListenable: progressNotifier,
            builder: (_, progress, __) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(
                  value: progress.totalItems > 0 ? progress.fraction : null,
                ),
                const SizedBox(height: 12),
                Text(
                  progress.totalItems > 0
                      ? '${progress.stage}: ${progress.completedItems} / ${progress.totalItems} files'
                      : '${progress.stage}...',
                  style: TextStyle(color: colors.inkMuted, fontSize: 13),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: cancelToken.cancel,
              child: Text('Cancel', style: TextStyle(color: colors.inkMuted)),
            ),
          ],
        ),
      ),
    );

    try {
      await ref.read(backupServiceProvider).restoreBackup(
            backupFile: File(path),
            recoveryPhrase: phrase,
            cancelToken: cancelToken,
            onProgress: (p) => progressNotifier.value = p,
          );
      await LocalSettingsService.instance.setBool('has_completed_onboarding', true);
      await LocalSettingsService.instance.setBool('recovery_phrase_confirmed', true);
      ref.invalidate(albumsProvider);
      ref.invalidate(diaryEntriesProvider);
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      context.go('/home');
    } on BackupCancelledException {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Restore cancelled.')),
      );
    } on BackupAuthException {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Incorrect recovery phrase for this backup.')),
      );
    } catch (_) {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not restore backup. Please check the file.')),
      );
    } finally {
      progressNotifier.dispose();
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.kiokuColors;
    final typography = Theme.of(context).textTheme;

    final pages = [
      const _OnboardingPageData(
        icon: Icons.lock_outline_rounded,
        title: 'Private On Your Device',
        subtitle:
            'Your diary is sealed with on-device encryption. No cloud servers, no sharing networks, and no trackers — 100% offline and yours.',
        pill: 'Encrypted Vault',
      ),
      const _OnboardingPageData(
        icon: Icons.menu_book_rounded,
        title: 'Photos With Stories',
        subtitle:
            'Every detail is optional. Save photos and videos with a date, caption, or long-form story — now, later, or never.',
        pill: 'Flexible Memories',
      ),
      const _OnboardingPageData(
        icon: Icons.collections_bookmark_outlined,
        title: 'Add Many Now, Write Later',
        subtitle:
            'Import entire moments in bulk with no questions asked. A gentle "Needs details" shelf lets you revisit and write whenever you like.',
        pill: 'Effortless Journaling',
      ),
      const _OnboardingPageData(
        icon: Icons.vpn_key_outlined,
        title: '24-Word Recovery Phrase',
        subtitle:
            'Because Kioku has zero cloud servers, only your private 24-word recovery phrase can restore your vault if you switch devices. You can view it anytime in Settings.',
        pill: 'Zero Knowledge',
      ),
    ];

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.spacingLg,
            vertical: AppTheme.spacingMd,
          ),
          child: Column(
            children: [
              Align(
                alignment: Alignment.topRight,
                child: TextButton(
                  onPressed: _completeOnboarding,
                  child: Text(
                    'Skip',
                    style: typography.bodyMedium?.copyWith(
                      color: colors.inkMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: pages.length,
                  onPageChanged: (idx) => setState(() => _currentPage = idx),
                  itemBuilder: (context, index) {
                    final item = pages[index];
                    return LayoutBuilder(
                      builder: (context, constraints) => SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTheme.spacingMd,
                        ),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: constraints.maxHeight),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                          Container(
                            width: 104,
                            height: 104,
                            decoration: BoxDecoration(
                              color: colors.surfaceContainer,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: colors.shadow.withValues(alpha: 0.12),
                                  offset: const Offset(0, 4),
                                  blurRadius: 12,
                                ),
                              ],
                            ),
                            child: Icon(
                              item.icon,
                              size: 48,
                              color: colors.primary,
                            ),
                          ),
                          const SizedBox(height: AppTheme.spacingXl),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: colors.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(
                              item.pill,
                              style: typography.bodySmall?.copyWith(
                                color: colors.primary,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                          const SizedBox(height: AppTheme.spacingMd),
                          Text(
                            item.title,
                            textAlign: TextAlign.center,
                            style: typography.headlineSmall?.copyWith(
                              color: colors.ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: AppTheme.spacingMd),
                          Text(
                            item.subtitle,
                            textAlign: TextAlign.center,
                            style: typography.bodyMedium?.copyWith(
                              color: colors.inkMuted,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ),
                    );
                  },
                ),
              ),
              SmoothPageIndicator(
                controller: _pageController,
                count: pages.length,
                effect: ExpandingDotsEffect(
                  dotWidth: 8,
                  dotHeight: 8,
                  activeDotColor: colors.primary,
                  dotColor: colors.divider,
                  expansionFactor: 3,
                ),
              ),
              const SizedBox(height: AppTheme.spacingXl),
              SizedBox(
                width: double.infinity,
                child: ClayButton(
                  label: _currentPage == pages.length - 1 ? 'Get Started' : 'Continue',
                  icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                  onPressed: () {
                    if (_currentPage < pages.length - 1) {
                      _pageController.nextPage(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeInOut,
                      );
                    } else {
                      _completeOnboarding();
                    }
                  },
                ),
              ),
              const SizedBox(height: AppTheme.spacingSm),
              TextButton.icon(
                onPressed: () => _restoreFromBackup(colors),
                icon: Icon(Icons.restore_rounded, size: 18, color: colors.primary),
                label: Text(
                  'Restore from backup',
                  style: typography.bodyMedium?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: AppTheme.spacingMd),
            ],
          ),
        ),
      ),
    );
  }
}

class _OnboardingPageData {
  final IconData icon;
  final String title;
  final String subtitle;
  final String pill;

  const _OnboardingPageData({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.pill,
  });
}
