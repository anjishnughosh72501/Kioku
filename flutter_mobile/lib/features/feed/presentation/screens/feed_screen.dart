/// FeedScreen — day-grouped memory feed for the active album in the personal diary.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';

import 'package:flutter_mobile/core/models/memory.dart';
import 'package:flutter_mobile/core/providers.dart';
import 'package:flutter_mobile/core/theme/index.dart';
import 'package:flutter_mobile/features/feed/presentation/controllers/feed_controller.dart';
import 'package:flutter_mobile/features/feed/presentation/widgets/memory_card.dart';
import 'package:flutter_mobile/features/feed/presentation/widgets/album_dropdown.dart';
import 'package:flutter_mobile/features/auth/presentation/widgets/username_dialog.dart';
import 'package:flutter_mobile/shared/design_system/index.dart';
import 'package:flutter_mobile/shared/widgets/clay_card.dart';
import 'package:flutter_mobile/shared/widgets/create_album_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FeedScreen extends ConsumerStatefulWidget {
  const FeedScreen({super.key});

  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends ConsumerState<FeedScreen> {
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    SharedPreferences.getInstance().then((prefs) {
      final hasPrompted = prefs.getBool('kioku_username_prompted') ?? false;
      if (!hasPrompted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            UsernameDialog.showIfNeeded(context);
          }
        });
      }
    });
  }

  void _onScroll() {
    if (_scrollController.hasClients) {
      final current = _scrollController.offset;
      final max = _scrollController.position.maxScrollExtent;
      if (FeedController.shouldPrefetch(offset: current, maxScrollExtent: max)) {
        ref.read(memoriesProvider.notifier).loadMore();
      }
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.kiokuColors;
    final typography = Theme.of(context).textTheme;
    final memoriesAsync = ref.watch(memoriesProvider);

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => ref.read(memoriesProvider.notifier).refresh(),
          color: colors.primary,
          child: CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverAppBar(
                backgroundColor: colors.background,
                elevation: 0,
                scrolledUnderElevation: 2,
                shadowColor: colors.shadow.withValues(alpha: 0.15),
                floating: true,
                snap: true,
                pinned: false,
                toolbarHeight: 88,
                expandedHeight: 88,
                flexibleSpace: FlexibleSpaceBar(
                  collapseMode: CollapseMode.parallax,
                  background: _buildHeader(colors, typography)
                      .animate()
                      .fadeIn(duration: 350.ms)
                      .slideY(begin: -0.06, end: 0, duration: 300.ms),
                ),
              ),
              ..._buildFeedSlivers(memoriesAsync, colors, typography),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(
    AppColors colors,
    TextTheme typography,
  ) {
    final username = ref.watch(usernameProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.spacingMd,
        4,
        AppTheme.spacingMd,
        4,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.divider, width: 1),
              boxShadow: [
                BoxShadow(
                  color: colors.shadow.withValues(alpha: 0.08),
                  offset: const Offset(0, 2),
                  blurRadius: 6,
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Image.asset('assets/kiokulogo.jpg', fit: BoxFit.cover),
          ),
          const SizedBox(width: AppTheme.spacingMd),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Konnichiwa $username!',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: typography.displayMedium?.copyWith(
                    color: colors.ink,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 2),
                AlbumDropdown(
                  albums: ref.watch(albumsProvider).valueOrNull ?? [],
                  activeAlbumId: ref.watch(activeAlbumProvider),
                  colors: colors,
                  typography: typography,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildFeedSlivers(
    AsyncValue<List<KiokuMemory>> memoriesAsync,
    AppColors colors,
    TextTheme typography,
  ) {
    final loading = memoriesAsync.isLoading && memoriesAsync.value == null;
    final error = memoriesAsync.error;
    final items = memoriesAsync.value ?? <KiokuMemory>[];

    if (loading) {
      return [
        const SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: AppTheme.spacingMd),
            child: MemorySkeleton(),
          ),
        ),
      ];
    }

    if (error != null) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _buildErrorState(error, colors, typography),
        ),
      ];
    }

    if (items.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _buildEmptyState(colors, typography),
        ),
      ];
    }

    final grouped = ref.watch(groupedMemoriesProvider);

    final entries = <_FeedEntry>[];
    for (final group in grouped) {
      entries.add(_FeedDayHeaderEntry(group.day));
      for (final memory in group.items) {
        entries.add(_FeedMemoryEntry(memory));
      }
    }

    return [
      SliverPadding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spacingMd,
          vertical: AppTheme.spacingSm,
        ),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, index) {
              final entry = entries[index];

              if (entry is _FeedDayHeaderEntry) {
                return _buildDayHeader(entry.day, colors, typography);
              }

              if (entry is _FeedMemoryEntry) {
                final memory = entry.memory;
                return Padding(
                  key: ValueKey('memory_${memory.id}'),
                  padding: const EdgeInsets.only(bottom: AppTheme.spacingMd),
                  child: MemoryCard(
                    item: memory,
                    colors: colors,
                    typography: typography,
                  ),
                );
              }

              return const SizedBox.shrink();
            },
            childCount: entries.length,
          ),
        ),
      ),
      Consumer(
        builder: (context, ref, _) {
          final isPaginating = ref.watch(isPaginatingMemoriesProvider);
          if (!isPaginating) return const SliverToBoxAdapter(child: SizedBox(height: 80));
          return SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ];
  }

  Widget _buildDayHeader(DateTime day, AppColors colors, TextTheme typography) {
    return Padding(
      padding: const EdgeInsets.only(
        top: AppTheme.spacingLg,
        bottom: AppTheme.spacingSm,
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              _formatDayHeader(day),
              style: typography.bodySmall?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w600,
                fontSize: 11,
              ),
            ),
          ),
          const SizedBox(width: AppTheme.spacingSm),
          Expanded(
            child: Divider(
              color: colors.divider,
              thickness: 0.8,
            ),
          ),
        ],
      ),
    );
  }

  String _formatDayHeader(DateTime day) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final target = DateTime(day.year, day.month, day.day);

    if (target == today) return 'Today';
    if (target == yesterday) return 'Yesterday';

    final weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    final wd = weekdays[day.weekday - 1];
    final m = months[day.month - 1];
    return '$wd, $m ${day.day}${day.year != now.year ? ', ${day.year}' : ''}';
  }

  Widget _buildErrorState(Object error, AppColors colors, TextTheme typography) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spacingXl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lock_clock_outlined, size: 48, color: colors.inkSubtle),
            const SizedBox(height: AppTheme.spacingMd),
            Text(
              'Could not load diary',
              style: typography.headlineSmall?.copyWith(
                color: colors.ink,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: AppTheme.spacingSm),
            Text(
              error.toString(),
              textAlign: TextAlign.center,
              style: typography.bodyMedium?.copyWith(color: colors.inkMuted),
            ),
            const SizedBox(height: AppTheme.spacingLg),
            ClayButton(
              label: 'Retry',
              onPressed: () => ref.read(memoriesProvider.notifier).refresh(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(AppColors colors, TextTheme typography) {
    final albums = ref.watch(albumsProvider).valueOrNull ?? [];
    final hasAlbums = albums.isNotEmpty;

    return KiokuEmptyState(
      icon: hasAlbums ? Icons.add_photo_alternate_outlined : Icons.collections_bookmark_outlined,
      title: hasAlbums ? 'Your diary is ready' : 'Start your diary',
      subtitle: hasAlbums
          ? 'Tap the button below to add your first photo or story.'
          : 'Create your first album to begin preserving memories.',
      buttonText: hasAlbums ? 'Add Entry' : 'Create Album',
      onButtonPressed: () async {
        if (hasAlbums) {
          context.push('/upload');
        } else {
          final name = await CreateAlbumDialog.show(context);
          if (name != null && mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Album "$name" created')),
            );
          }
        }
      },
      secondaryButtonText: hasAlbums ? 'Create another album' : null,
      onSecondaryPressed: hasAlbums
          ? () async {
              final name = await CreateAlbumDialog.show(context);
              if (name != null && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Album "$name" created')),
                );
              }
            }
          : null,
    );
  }
}

sealed class _FeedEntry {}

class _FeedDayHeaderEntry extends _FeedEntry {
  _FeedDayHeaderEntry(this.day);
  final DateTime day;
}

class _FeedMemoryEntry extends _FeedEntry {
  _FeedMemoryEntry(this.memory);
  final KiokuMemory memory;
}
