/// DownloadsScreen — Live view of active, queued, waiting-for-peer, failed,
/// and completed peer-to-peer transfers backed by [TransferRepository].
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers.dart';
import '../../../../core/theme/index.dart';
import '../../../../shared/widgets/clay_card.dart';
import '../../../transfers/domain/models/transfer_models.dart';
import 'storage_manager_screen.dart';

class DownloadsScreen extends ConsumerWidget {
  const DownloadsScreen({super.key});

  String _stateLabel(ReplicaState state) {
    switch (state) {
      case ReplicaState.notDownloaded:
        return 'Not downloaded';
      case ReplicaState.queued:
        return 'Queued';
      case ReplicaState.waitingForPeer:
        return 'Waiting for peer';
      case ReplicaState.connecting:
        return 'Connecting';
      case ReplicaState.downloading:
        return 'Downloading';
      case ReplicaState.verifying:
        return 'Verifying';
      case ReplicaState.available:
        return 'Completed';
      case ReplicaState.failed:
        return 'Failed';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.kiokuColors;
    final jobsAsync = ref.watch(transferJobsProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        elevation: 0,
        title: Text(
          'Downloads',
          style: TextStyle(color: colors.ink, fontWeight: FontWeight.w600),
        ),
      ),
      body: jobsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Could not load transfers: $err',
              style: TextStyle(color: colors.danger),
            ),
          ),
        ),
        data: (jobs) {
          if (jobs.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.swap_vert_rounded, size: 48, color: colors.inkMuted),
                    const SizedBox(height: 12),
                    Text(
                      'No transfers yet',
                      style: TextStyle(
                        color: colors.ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Direct peer-to-peer downloads and uploads will appear here.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.inkMuted, fontSize: 13),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            itemCount: jobs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) {
              final job = jobs[i];
              return ClayCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '${job.direction == TransferDirection.send ? 'Sending' : 'Receiving'} · ${job.variantId}',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.ink,
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        Text(
                          _stateLabel(job.state),
                          style: TextStyle(
                            color: job.state == ReplicaState.failed
                                ? colors.danger
                                : (job.state == ReplicaState.available
                                    ? colors.success
                                    : colors.inkMuted),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${StorageManagerScreen.formatBytes(job.bytesTransferred)} / ${StorageManagerScreen.formatBytes(job.totalBytes)}',
                      style: TextStyle(color: colors.inkMuted, fontSize: 12),
                    ),
                    if (job.state == ReplicaState.downloading ||
                        job.state == ReplicaState.verifying) ...[
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: job.progress,
                        color: colors.primary,
                        backgroundColor: colors.dividerLight,
                      ),
                    ],
                    if (job.errorMessage != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        job.errorMessage!,
                        style: TextStyle(color: colors.danger, fontSize: 12),
                      ),
                    ],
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
