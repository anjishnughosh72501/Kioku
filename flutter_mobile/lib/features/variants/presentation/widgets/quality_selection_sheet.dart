/// QualitySelectionSheet — Lets users inspect and pick Low, Regular, or Original
/// variants for a logical media item, showing local status, peer availability,
/// file sizes, download progress, and safe local removal.
library;

import 'package:flutter/material.dart';

import '../../../../core/theme/index.dart';
import '../../../../shared/widgets/clay_card.dart';
import '../../../downloads/presentation/screens/storage_manager_screen.dart';
import '../../../transfers/domain/models/transfer_models.dart';
import '../../domain/models/variant_models.dart';

class VariantDisplayOption {
  final QualityProfile profile;
  final int? actualSizeBytes;
  final int? estimatedSizeBytes;
  final ReplicaState localState;
  final int availablePeerCount;
  final bool originalUploaderOffline;
  final double? downloadProgress; // 0.0..1.0 when downloading
  final String? transferSourceLabel;

  const VariantDisplayOption({
    required this.profile,
    this.actualSizeBytes,
    this.estimatedSizeBytes,
    this.localState = ReplicaState.notDownloaded,
    this.availablePeerCount = 0,
    this.originalUploaderOffline = false,
    this.downloadProgress,
    this.transferSourceLabel,
  });

  bool get isLocal => localState == ReplicaState.available;

  String get sizeLabel {
    if (actualSizeBytes != null) {
      return StorageManagerScreen.formatBytes(actualSizeBytes!);
    }
    if (estimatedSizeBytes != null) {
      return 'Est. ${StorageManagerScreen.formatBytes(estimatedSizeBytes!)}';
    }
    return 'Size unknown';
  }

  String get availabilityLabel {
    switch (localState) {
      case ReplicaState.available:
        return 'Available locally';
      case ReplicaState.downloading:
        return transferSourceLabel != null
            ? 'Downloading from $transferSourceLabel'
            : 'Downloading';
      case ReplicaState.connecting:
        return 'Connecting to peer';
      case ReplicaState.verifying:
        return 'Verifying integrity';
      case ReplicaState.queued:
        return 'Queued';
      case ReplicaState.waitingForPeer:
        return originalUploaderOffline
            ? 'Original uploader offline — waiting for peer'
            : 'Waiting for a peer';
      case ReplicaState.failed:
        return 'Download failed — tap to retry';
      case ReplicaState.notDownloaded:
        if (availablePeerCount > 0) {
          return 'Available from $availablePeerCount ${availablePeerCount == 1 ? 'member' : 'members'}';
        }
        if (originalUploaderOffline) {
          return 'Original uploader offline';
        }
        return 'No known copy available';
    }
  }
}

class QualitySelectionSheet extends StatelessWidget {
  const QualitySelectionSheet({
    super.key,
    required this.options,
    required this.onSelectDownload,
    this.onRemoveLocal,
  });

  final List<VariantDisplayOption> options;
  final ValueChanged<QualityProfile> onSelectDownload;
  final ValueChanged<QualityProfile>? onRemoveLocal;

  static Future<void> show(
    BuildContext context, {
    required List<VariantDisplayOption> options,
    required ValueChanged<QualityProfile> onSelectDownload,
    ValueChanged<QualityProfile>? onRemoveLocal,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => QualitySelectionSheet(
        options: options,
        onSelectDownload: onSelectDownload,
        onRemoveLocal: onRemoveLocal,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.kiokuColors;

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: colors.divider,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Photo Quality',
            style: TextStyle(
              color: colors.ink,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Choose which version to keep on this device.',
            style: TextStyle(color: colors.inkMuted, fontSize: 13),
          ),
          const SizedBox(height: 16),
          for (final opt in options) ...[
            ClayCard(
              padding: const EdgeInsets.all(14),
              onTap: opt.isLocal
                  ? null
                  : () {
                      Navigator.of(context).pop();
                      onSelectDownload(opt.profile);
                    },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${opt.profile.label} — ${opt.profile.subtitle}',
                              style: TextStyle(
                                color: colors.ink,
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              opt.availabilityLabel,
                              style: TextStyle(
                                color: opt.localState == ReplicaState.failed
                                    ? colors.danger
                                    : (opt.isLocal ? colors.success : colors.inkMuted),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        opt.sizeLabel,
                        style: TextStyle(
                          color: colors.ink,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  if (opt.localState == ReplicaState.downloading &&
                      opt.downloadProgress != null) ...[
                    const SizedBox(height: 10),
                    LinearProgressIndicator(
                      value: opt.downloadProgress!.clamp(0.0, 1.0),
                      backgroundColor: colors.dividerLight,
                      color: colors.primary,
                    ),
                  ],
                  if (opt.isLocal && onRemoveLocal != null) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () {
                          Navigator.of(context).pop();
                          onRemoveLocal!(opt.profile);
                        },
                        icon: Icon(Icons.delete_outline_rounded, size: 16, color: colors.inkMuted),
                        label: Text(
                          'Remove local copy',
                          style: TextStyle(color: colors.inkMuted, fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}
