import 'package:flutter/material.dart';

import '../core/theme_tokens.dart';
import '../models/crypto_pq_models.dart';
import '../providers/trustchain_controller.dart';

/// Ledger line from `GET /blockchain/status` — spec copy: **Ledger Synced** / **Ledger Diverged**.
class LedgerConsensusChip extends StatelessWidget {
  const LedgerConsensusChip({
    super.key,
    required this.controller,
    this.compact = false,
  });

  final TrustchainController controller;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final status = controller.blockchainStatus;
    final Color borderColor;
    final Color fg;
    final String label;

    if (controller.usingMockData) {
      borderColor = TrustchainColors.neonGreen.withValues(alpha: 0.55);
      fg = TrustchainColors.neonGreen;
      label = 'Ledger Synced (demo)';
    } else if (status == null) {
      borderColor = TrustchainColors.textMuted.withValues(alpha: 0.45);
      fg = TrustchainColors.textMuted;
      label = 'Ledger status unavailable';
    } else if (status.consensus == true) {
      borderColor = TrustchainColors.neonGreen.withValues(alpha: 0.65);
      fg = TrustchainColors.neonGreen;
      label = 'Ledger Synced';
    } else if (status.consensus == false) {
      borderColor = TrustchainColors.neonRed.withValues(alpha: 0.65);
      fg = TrustchainColors.neonRed;
      label = 'Ledger Diverged';
    } else {
      borderColor = TrustchainColors.neonAmber.withValues(alpha: 0.5);
      fg = TrustchainColors.neonAmber;
      label = 'Ledger status unclear';
    }

    final pad = compact
        ? const EdgeInsets.symmetric(horizontal: 8, vertical: 4)
        : const EdgeInsets.symmetric(horizontal: 12, vertical: 8);

    return Container(
      padding: pad,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(compact ? 8 : 10),
        border: Border.all(color: borderColor, width: compact ? 1 : 1.5),
        color: fg.withValues(alpha: 0.08),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.hub_outlined, size: compact ? 15 : 18, color: fg),
          SizedBox(width: compact ? 6 : 8),
          Flexible(
            child: Text(
              label,
              style: (compact ? textTheme.labelMedium : textTheme.labelLarge)
                  ?.copyWith(
                color: fg,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (!compact && status?.networkHeight != null) ...[
            const SizedBox(width: 10),
            Text(
              'h=${status!.networkHeight}',
              style: textTheme.labelSmall?.copyWith(color: TrustchainColors.textMuted),
            ),
          ],
        ],
      ),
    );
  }
}

/// Shown only when `GET /crypto/pq/status` returns `enabled: true`.
class PqcEnabledBadge extends StatelessWidget {
  const PqcEnabledBadge({super.key, required this.status});

  final PqcStatusPayload? status;

  @override
  Widget build(BuildContext context) {
    if (status?.enabled != true) return const SizedBox.shrink();
    final textTheme = Theme.of(context).textTheme;
    const fg = TrustchainColors.chipNeutral;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: fg.withValues(alpha: 0.55)),
        color: fg.withValues(alpha: 0.1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.enhanced_encryption_outlined, size: 16, color: fg),
          const SizedBox(width: 6),
          Text(
            'PQC Enabled',
            style: textTheme.labelMedium?.copyWith(
              color: fg,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
