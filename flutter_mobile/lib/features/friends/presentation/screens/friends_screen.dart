/// FriendsScreen — Friend codes, invitations, requests, and blocking.
///
/// Displays live state from [FriendsRepository] with honest unconfigured /
/// offline / empty states (no hardcoded demo records).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/networking/kioku_api_config.dart';
import '../../../../core/providers.dart';
import '../../../../core/theme/index.dart';
import '../../../../shared/widgets/clay_card.dart';
import '../../domain/models/friend_models.dart';

class FriendsScreen extends ConsumerStatefulWidget {
  const FriendsScreen({super.key});

  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  final _codeController = TextEditingController();
  bool _busy = false;
  String? _statusMessage;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _sendRequest() async {
    final code = _codeController.text.trim();
    if (code.isEmpty) return;
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      await ref.read(friendsRepositoryProvider).sendRequestByCode(code);
      _codeController.clear();
      ref.invalidate(friendRelationshipsProvider);
      if (mounted) {
        setState(() => _statusMessage = 'Friend request sent.');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = e.toString());
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.kiokuColors;
    final relationshipsAsync = ref.watch(friendRelationshipsProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        elevation: 0,
        title: Text(
          'Friends',
          style: TextStyle(color: colors.ink, fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh friends',
            icon: Icon(Icons.refresh_rounded, color: colors.ink),
            onPressed: () => ref.invalidate(friendRelationshipsProvider),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (!KiokuApiConfig.isConfigured)
            ClayCard(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Coordination server is not configured yet. Set KIOKU_API_URL at build time to enable accounts, friend codes, and shared libraries. Local diary storage continues to work offline.',
                style: TextStyle(color: colors.inkMuted, fontSize: 13),
              ),
            )
          else ...[
            ClayCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Add a friend',
                    style: TextStyle(
                      color: colors.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _codeController,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                            hintText: 'Friend code (e.g. ABCD-2345)',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: _busy ? null : _sendRequest,
                        child: const Text('Send'),
                      ),
                    ],
                  ),
                  if (_statusMessage != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _statusMessage!,
                      style: TextStyle(color: colors.inkMuted, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            relationshipsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => ClayCard(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Could not load friends: $err',
                  style: TextStyle(color: colors.danger, fontSize: 13),
                ),
              ),
              data: (rels) {
                if (rels.isEmpty) {
                  return ClayCard(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      'No friends or pending requests yet.',
                      style: TextStyle(color: colors.inkMuted),
                    ),
                  );
                }
                final repo = ref.read(friendsRepositoryProvider);
                return Column(
                  children: [
                    for (final r in rels) ...[
                      ClayCard(
                        padding: const EdgeInsets.all(12),
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(r.displayName, style: TextStyle(color: colors.ink)),
                          subtitle: Text(
                            '@${r.handle} · ${r.status.wireValue}'
                            '${r.status == FriendshipStatus.pending ? ' (${r.direction.wireValue})' : ''}',
                            style: TextStyle(color: colors.inkMuted, fontSize: 12),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (r.status == FriendshipStatus.pending &&
                                  r.direction == FriendshipDirection.incoming)
                                IconButton(
                                  tooltip: 'Accept',
                                  icon: Icon(Icons.check_rounded, color: colors.success),
                                  onPressed: () async {
                                    await repo.acceptRequest(r.peerId);
                                    ref.invalidate(friendRelationshipsProvider);
                                  },
                                ),
                              if (r.status == FriendshipStatus.pending)
                                IconButton(
                                  tooltip: 'Reject / Cancel',
                                  icon: Icon(Icons.close_rounded, color: colors.danger),
                                  onPressed: () async {
                                    await repo.rejectRequest(r.peerId);
                                    ref.invalidate(friendRelationshipsProvider);
                                  },
                                ),
                              if (r.status == FriendshipStatus.accepted)
                                IconButton(
                                  tooltip: 'Remove friend',
                                  icon: Icon(Icons.person_remove_outlined, color: colors.inkMuted),
                                  onPressed: () async {
                                    await repo.removeFriend(r.peerId);
                                    ref.invalidate(friendRelationshipsProvider);
                                  },
                                ),
                              if (r.status == FriendshipStatus.blocked)
                                TextButton(
                                  onPressed: () async {
                                    await repo.unblockUser(r.peerId);
                                    ref.invalidate(friendRelationshipsProvider);
                                  },
                                  child: const Text('Unblock'),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
