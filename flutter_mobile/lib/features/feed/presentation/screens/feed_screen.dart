/// FeedScreen — day-grouped memory feed for the active album in the personal diary.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_mobile/core/models/diary_entry.dart';
import 'package:flutter_mobile/core/providers.dart';
import 'package:flutter_mobile/core/theme/index.dart';
import 'package:flutter_mobile/features/feed/presentation/widgets/memory_card.dart';
import 'package:flutter_mobile/features/feed/presentation/widgets/album_dropdown.dart';
import 'package:flutter_mobile/features/auth/presentation/widgets/username_dialog.dart';
import 'package:flutter_mobile/shared/design_system/index.dart';
import 'package:flutter_mobile/shared/widgets/create_album_dialog.dart';

sealed class _FeedEntry {}

class _FeedDayHeaderEntry extends _FeedEntry {
  final DateTime? day; // null for "No date" group
  _FeedDayHeaderEntry(this.day);
}

class _FeedMemoryEntry extends _FeedEntry {
  final DiaryEntry entry;
  _FeedMemoryEntry(this.entry);
}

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
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 400) {
      final activeAlbumId = ref.read(activeAlbumProvider);
      ref.read(paginatedEntriesPagerProvider(activeAlbumId).notifier).loadMore();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  List<_FeedEntry> _groupEntries(List<DiaryEntry> items) {
    final datedEntries = <DateTime, List<DiaryEntry>>{};
    final undatedEntries = <DiaryEntry>[];

    for (final item in items) {
      if (!item.isUndated) {
        final date = item.datedDate!;
        final dayKey = DateTime(date.year, date.month, date.day);
        datedEntries.putIfAbsent(dayKey, () => []).add(item);
      } else {
        undatedEntries.add(item);
      }
    }

    final sortedKeys = datedEntries.keys.toList()..sort((a, b) => b.compareTo(a));

    final feedEntries = <_FeedEntry>[];
    for (final day in sortedKeys) {
      feedEntries.add(_FeedDayHeaderEntry(day));
      for (final item in datedEntries[day]!) {
        feedEntries.add(_FeedMemoryEntry(item));
      }
    }

    if (undatedEntries.isNotEmpty) {
      feedEntries.add(_FeedDayHeaderEntry(null)); // "No date" group at the end
      for (final item in undatedEntries) {
        feedEntries.add(_FeedMemoryEntry(item));
      }
    }

    return feedEntries;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.kiokuColors;
    final typography = Theme.of(context).textTheme;
    final activeAlbumId = ref.watch(activeAlbumProvider);
    final entriesAsync = ref.watch(paginatedEntriesProvider(activeAlbumId));
    final pagerState = ref.watch(paginatedEntriesPagerProvider(activeAlbumId));

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () async {
            ref.read(paginatedEntriesPagerProvider(activeAlbumId).notifier).reset();
            ref.invalidate(diaryEntriesProvider(activeAlbumId));
          },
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
              ..._buildFeedSlivers(entriesAsync, colors, typography),
              if (pagerState.isLoadingMore)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(AppColors colors, TextTheme typography) {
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
    AsyncValue<List<DiaryEntry>> entriesAsync,
    AppColors colors,
    TextTheme typography,
  ) {
    return entriesAsync.when(
      loading: () => [
        const SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: AppTheme.spacingMd),
            child: MemorySkeleton(),
          ),
        ),
      ],
      error: (error, _) => [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _buildErrorState(error, colors, typography),
        ),
      ],
      data: (items) {
        if (items.isEmpty) {
          return [
            SliverFillRemaining(
              hasScrollBody: false,
              child: _buildEmptyState(colors, typography),
            ),
          ];
        }

        final feedEntries = _groupEntries(items);

        return [
          SliverPadding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTheme.spacingMd,
              vertical: AppTheme.spacingSm,
            ),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final item = feedEntries[index];

                  if (item is _FeedDayHeaderEntry) {
                    return _buildDayHeader(item.day, colors, typography);
                  }

                  if (item is _FeedMemoryEntry) {
                    final entry = item.entry;
                    return RepaintBoundary(
                      key: ValueKey('entry_${entry.id}'),
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: AppTheme.spacingMd),
                        child: MemoryCard(
                          item: entry,
                          colors: colors,
                          typography: typography,
                        ),
                      ),
                    );
                  }

                  return const SizedBox.shrink();
                },
                childCount: feedEntries.length,
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 80)),
        ];
      },
    );
  }

  Widget _buildDayHeader(DateTime? day, AppColors colors, TextTheme typography) {
    final title = day != null ? _formatDayHeader(day) : 'No date';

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
              title,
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
            Icon(Icons.error_outline, size: 48, color: colors.danger),
            const SizedBox(height: AppTheme.spacingMd),
            Text(
              'Could not load your diary',
              style: typography.headlineSmall?.copyWith(color: colors.ink),
            ),
            const SizedBox(height: AppTheme.spacingSm),
            Text(
              '$error',
              style: typography.bodySmall?.copyWith(color: colors.inkMuted),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(AppColors colors, TextTheme typography) {
    final albums = ref.watch(albumsProvider).valueOrNull ?? [];
    if (albums.isEmpty) {
      return KiokuEmptyState(
        icon: Icons.photo_library_outlined,
        title: 'Start your private diary',
        subtitle: 'Create your first album to collect and preserve memories on your device.',
        buttonText: 'Create Album',
        onButtonPressed: () => CreateAlbumDialog.show(context),
      );
    }

    return KiokuEmptyState(
      icon: Icons.camera_alt_outlined,
      title: 'This album is empty',
      subtitle: 'Add a photo or video to begin your story in this album.',
      buttonText: 'Add Entry',
      onButtonPressed: () => context.push('/upload'),
    );
  }
}
