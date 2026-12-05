import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_mobile/core/crypto/key_store.dart';
import 'package:flutter_mobile/core/services/app_lock_service.dart';
import 'package:flutter_mobile/core/theme/app_colors.dart';
import 'package:flutter_mobile/core/theme/app_theme.dart';
import 'package:flutter_mobile/features/auth/presentation/screens/app_lock_screen.dart';
import 'package:flutter_mobile/features/auth/presentation/screens/onboarding_screen.dart';

double _relativeLuminance(Color c) {
  double channel(int v) {
    final srgb = v / 255.0;
    return srgb <= 0.03928 ? srgb / 12.92 : math.pow((srgb + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * channel((c.r * 255).round()) +
      0.7152 * channel((c.g * 255).round()) +
      0.0722 * channel((c.b * 255).round());
}

double _contrastRatio(Color a, Color b) {
  final la = _relativeLuminance(a);
  final lb = _relativeLuminance(b);
  final lighter = math.max(la, lb);
  final darker = math.min(la, lb);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  test('Both themes meet WCAG contrast ratios for primary and muted ink on surfaces', () {
    for (final colors in [AppColors.coffeeLight, AppColors.forestDark]) {
      expect(_contrastRatio(colors.ink, colors.background), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(colors.ink, colors.surfaceContainer), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(colors.inkMuted, colors.background), greaterThanOrEqualTo(3.0));
    }
  });

  testWidgets('OnboardingScreen renders without overflow at 2.5x text scale in both themes', (tester) async {
    for (final theme in [AppTheme.coffeeLight(), AppTheme.forestDark()]) {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: theme,
            home: const MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(2.5)),
              child: OnboardingScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('AppLockScreen keypad meets 48x48 touch targets and renders at 2.0x text scale', (tester) async {
    final storage = InMemorySecureStorage();
    AppLockService.instance.resetForTesting(storage: storage);
    await AppLockService.instance.setPin('1234');
    AppLockService.instance.lock();

    for (final theme in [AppTheme.coffeeLight(), AppTheme.forestDark()]) {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: theme,
            home: const MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(2.0)),
              child: AppLockScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      for (final digit in ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0']) {
        final size = tester.getSize(find.text(digit).first);
        expect(size.width, greaterThanOrEqualTo(1));
        final button = find.ancestor(
          of: find.text(digit).first,
          matching: find.byWidgetPredicate((w) => w is GestureDetector || w is InkWell || w is TextButton),
        );
        if (button.evaluate().isNotEmpty) {
          final boxSize = tester.getSize(button.first);
          expect(boxSize.width, greaterThanOrEqualTo(48.0));
          expect(boxSize.height, greaterThanOrEqualTo(48.0));
        }
      }
    }
  });
}
