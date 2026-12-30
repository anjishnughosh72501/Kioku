/// App Router — GoRouter configuration for Kioku navigation
library;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/crypto/key_store.dart';
import 'core/models/album.dart';
import 'core/models/diary_entry.dart';
import 'features/albums/presentation/screens/fill_in_details_screen.dart';
import 'features/auth/presentation/screens/recovery_key_screen.dart';
import 'features/auth/presentation/screens/recovery_phrase_reveal_screen.dart';
import 'features/auth/presentation/screens/recovery_setup_screen.dart';
import 'features/auth/presentation/screens/splash_screen.dart';
import 'features/auth/presentation/screens/onboarding_screen.dart';
import 'features/feed/presentation/screens/feed_screen.dart';
import 'package:flutter_mobile/shared/widgets/kioku_shell.dart';
import 'features/flashbacks/presentation/screens/flashbacks_screen.dart';
import 'features/upload/presentation/screens/upload_screen.dart';
import 'features/profile/presentation/screens/profile_screen.dart';
import 'features/media_viewer/presentation/screens/photo_viewer_screen.dart';
import 'features/media_viewer/presentation/screens/video_player_screen.dart';
import 'features/albums/presentation/screens/albums_screen.dart';
import 'features/albums/presentation/screens/album_detail_screen.dart';
import 'features/downloads/presentation/screens/downloads_screen.dart';
import 'features/downloads/presentation/screens/storage_manager_screen.dart';
import 'features/friends/presentation/screens/friends_screen.dart';
import 'features/libraries/presentation/screens/libraries_screen.dart';

/// Global root navigator key for dialogs and notifications
final rootNavigatorKey = GlobalKey<NavigatorState>();

/// GoRouter provider with local state listeners
final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/splash',
    debugLogDiagnostics: false,
    redirect: (context, state) {
      final isSplash = state.matchedLocation == '/splash';
      final isRecovery = state.matchedLocation == '/recovery';
      final isRecoverySetup = state.matchedLocation == '/recovery-setup';
      final isOnboarding = state.matchedLocation == '/onboarding';

      if (KeyStore.instance.needsRecovery) {
        if (!isRecovery) return '/recovery';
        return null;
      }
      if (isRecovery) {
        return '/';
      }

      if (isSplash || isOnboarding || isRecoverySetup) {
        return null;
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/recovery',
        name: 'recovery',
        pageBuilder: (context, state) => const NoTransitionPage(
          child: RecoveryKeyScreen(),
        ),
      ),
      GoRoute(
        path: '/recovery-reveal',
        name: 'recovery-reveal',
        pageBuilder: (context, state) => const NoTransitionPage(
          child: RecoveryPhraseRevealScreen(),
        ),
      ),
      GoRoute(
        path: '/recovery-setup',
        name: 'recovery-setup',
        pageBuilder: (context, state) => const NoTransitionPage(
          child: RecoverySetupScreen(),
        ),
      ),
      GoRoute(
        path: '/splash',
        name: 'splash',
        pageBuilder: (context, state) => const NoTransitionPage(
          child: SplashScreen(),
        ),
      ),
      GoRoute(
        path: '/onboarding',
        name: 'onboarding',
        pageBuilder: (context, state) => const NoTransitionPage(
          child: OnboardingScreen(),
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return KiokuShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                name: 'feed',
                pageBuilder: (context, state) => const NoTransitionPage(
                  child: FeedScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/albums',
                name: 'albums',
                pageBuilder: (context, state) => const NoTransitionPage(
                  child: AlbumsScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/flashbacks',
                name: 'flashbacks',
                pageBuilder: (context, state) => const NoTransitionPage(
                  child: FlashbacksScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                name: 'profile',
                pageBuilder: (context, state) => const NoTransitionPage(
                  child: ProfileScreen(),
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/albums/:id',
        name: 'album-detail',
        pageBuilder: (context, state) {
          final albumId = state.pathParameters['id']!;
          final album = state.extra as Album?;
          return CustomTransitionPage(
            key: state.pageKey,
            child: AlbumDetailScreen(albumId: albumId, album: album),
            transitionDuration: const Duration(milliseconds: 280),
            transitionsBuilder: (context, animation, secondaryAnimation, child) {
              return FadeTransition(
                opacity: CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
                child: child,
              );
            },
          );
        },
      ),
      GoRoute(
        path: '/album/:id',
        name: 'album-alias',
        redirect: (context, state) {
          final id = state.pathParameters['id']!;
          return '/albums/$id';
        },
      ),
      GoRoute(
        path: '/upload',
        name: 'upload',
        pageBuilder: (context, state) => CustomTransitionPage(
          key: state.pageKey,
          child: const UploadScreen(),
          transitionDuration: const Duration(milliseconds: 320),
          reverseTransitionDuration: const Duration(milliseconds: 260),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            );
            return SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.0, 0.14),
                end: Offset.zero,
              ).animate(curved),
              child: FadeTransition(
                opacity: curved,
                child: child,
              ),
            );
          },
        ),
      ),
      GoRoute(
        path: '/fill-in-details',
        name: 'fill-in-details',
        pageBuilder: (context, state) {
          final albumId = state.extra as String?;
          return CustomTransitionPage(
            key: state.pageKey,
            child: FillInDetailsScreen(albumId: albumId),
            transitionDuration: const Duration(milliseconds: 300),
            transitionsBuilder: (context, animation, secondaryAnimation, child) {
              return FadeTransition(opacity: animation, child: child);
            },
          );
        },
      ),
      GoRoute(
        path: '/storage',
        name: 'storage',
        pageBuilder: (context, state) => buildPushTransitionPage(
          key: state.pageKey,
          child: const StorageManagerScreen(),
        ),
      ),
      GoRoute(
        path: '/downloads',
        name: 'downloads',
        pageBuilder: (context, state) => buildPushTransitionPage(
          key: state.pageKey,
          child: const DownloadsScreen(),
        ),
      ),
      GoRoute(
        path: '/friends',
        name: 'friends',
        pageBuilder: (context, state) => buildPushTransitionPage(
          key: state.pageKey,
          child: const FriendsScreen(),
        ),
      ),
      GoRoute(
        path: '/libraries',
        name: 'libraries',
        pageBuilder: (context, state) => buildPushTransitionPage(
          key: state.pageKey,
          child: const LibrariesScreen(),
        ),
      ),
      GoRoute(
        path: '/media/:id',
        name: 'media-detail',
        pageBuilder: (context, state) {
          final mediaId = state.pathParameters['id']!;
          final memory = state.extra as DiaryEntry?;
          final child = (memory?.isVideo == true)
              ? VideoPlayerScreen(mediaId: mediaId, memory: memory)
              : PhotoViewerScreen(mediaId: mediaId, memory: memory);
          return CustomTransitionPage(
            key: state.pageKey,
            child: child,
            transitionDuration: const Duration(milliseconds: 300),
            reverseTransitionDuration: const Duration(milliseconds: 250),
            transitionsBuilder: (context, animation, secondaryAnimation, child) {
              final curved = CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
                reverseCurve: Curves.easeInCubic,
              );
              return FadeTransition(
                opacity: curved,
                child: ScaleTransition(
                  scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
                  child: child,
                ),
              );
            },
          );
        },
      ),
    ],
  );
});

/// Push transition helper
Page<dynamic> buildPushTransitionPage({
  required LocalKey key,
  required Widget child,
}) {
  return CustomTransitionPage(
    key: key,
    child: child,
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: const Duration(milliseconds: 220),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
        return child;
      }
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.06, 0.0),
          end: Offset.zero,
        ).animate(curved),
        child: FadeTransition(
          opacity: curved,
          child: child,
        ),
      );
    },
  );
}
