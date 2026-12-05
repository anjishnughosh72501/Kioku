/// OnboardingScreen — 3-step walkthrough introducing private diary, stories, and bulk import.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';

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
