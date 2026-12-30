/// LibrariesScreen — Browse and create local-first personal & shared libraries.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers.dart';
import '../../../../core/theme/index.dart';
import '../../../../shared/widgets/clay_card.dart';

class LibrariesScreen extends ConsumerWidget {
  const LibrariesScreen({super.key});

  Future<void> _showCreateLibraryDialog(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final created = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Library'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'e.g. Japan Trip 2026'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final name = controller.text.trim();
              if (name.isNotEmpty) Navigator.of(ctx).pop(name);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (created == null || created.isEmpty) return;

    await ref.read(libraryRepositoryProvider).createLibrary(
          name: created,
          ownerUserId: 'local_user',
          isPersonal: false,
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.kiokuColors;
    final librariesAsync = ref.watch(librariesProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        elevation: 0,
        title: Text(
          'Libraries',
          style: TextStyle(color: colors.ink, fontWeight: FontWeight.w600),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCreateLibraryDialog(context, ref),
        backgroundColor: colors.primary,
        icon: const Icon(Icons.add_rounded, color: Colors.white),
        label: const Text('New Library', style: TextStyle(color: Colors.white)),
      ),
      body: librariesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Could not load libraries: $err',
              style: TextStyle(color: colors.danger),
            ),
          ),
        ),
        data: (libraries) {
          if (libraries.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.collections_bookmark_outlined, size: 48, color: colors.inkMuted),
                    const SizedBox(height: 12),
                    Text(
                      'No libraries yet',
                      style: TextStyle(color: colors.ink, fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Create a library to organize memories locally or share with friends.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.inkMuted, fontSize: 13),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            itemCount: libraries.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (ctx, i) {
              final lib = libraries[i];
              return ClayCard(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(
                      lib.isPersonal ? Icons.book_outlined : Icons.folder_shared_outlined,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            lib.name,
                            style: TextStyle(
                              color: colors.ink,
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            lib.isPersonal
                                ? 'Personal · On-device only'
                                : 'Shared · Key epoch ${lib.keyEpoch}',
                            style: TextStyle(color: colors.inkMuted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
