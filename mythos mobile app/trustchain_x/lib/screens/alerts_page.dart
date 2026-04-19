import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme_tokens.dart';
import '../models/security_alert.dart';
import '../providers/trustchain_controller.dart';
import '../utils/relative_time.dart';
import '../widgets/glass_card.dart';

class AlertsPage extends StatelessWidget {
  const AlertsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Consumer<TrustchainController>(
      builder: (context, controller, _) {
        final alerts = controller.state.alerts;
        return RefreshIndicator(
          color: TrustchainColors.neonCyan,
          onRefresh: controller.refresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 56, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Security alerts',
                        style: textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Live feed from the vehicle verification plane',
                        style: textTheme.bodyMedium?.copyWith(
                          color: TrustchainColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (alerts.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Text(
                      'No alerts yet — system nominal',
                      style: textTheme.bodyLarge?.copyWith(
                        color: TrustchainColors.textMuted,
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
                  sliver: SliverList.separated(
                    itemCount: alerts.length,
                    separatorBuilder: (context, index) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final alert = alerts[index];
                      final accent = _accent(alert.severity);
                      return GlassCard(
                        borderColor: accent.withValues(alpha: 0.35),
                        padding: const EdgeInsets.all(16),
                        child: InkWell(
                          onTap: () => _openDetail(context, alert),
                          borderRadius: BorderRadius.circular(16),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(_iconFor(alert.severity), color: accent),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      alert.title,
                                      style: textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '${alert.vehicleId} • ${formatRelativeTime(alert.at)}',
                                      style: textTheme.bodySmall?.copyWith(
                                        color: TrustchainColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_right_rounded,
                                  color: TrustchainColors.textMuted),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Color _accent(AlertSeverity severity) {
    switch (severity) {
      case AlertSeverity.threat:
        return TrustchainColors.neonRed;
      case AlertSeverity.warning:
        return TrustchainColors.neonAmber;
      case AlertSeverity.success:
        return TrustchainColors.neonGreen;
      case AlertSeverity.info:
        return TrustchainColors.neonCyan;
    }
  }

  IconData _iconFor(AlertSeverity severity) {
    switch (severity) {
      case AlertSeverity.threat:
        return Icons.gpp_maybe_rounded;
      case AlertSeverity.warning:
        return Icons.warning_amber_rounded;
      case AlertSeverity.success:
        return Icons.verified_rounded;
      case AlertSeverity.info:
        return Icons.info_outline_rounded;
    }
  }

  void _openDetail(BuildContext context, SecurityAlert alert) {
    final accent = _accent(alert.severity);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: GlassCard(
            borderColor: accent.withValues(alpha: 0.45),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(_iconFor(alert.severity), color: accent),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        alert.title,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '${alert.vehicleId} • ${formatRelativeTime(alert.at)}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: TrustchainColors.textMuted,
                      ),
                ),
                if (alert.detail != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    alert.detail!,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
