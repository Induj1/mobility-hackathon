import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/theme_tokens.dart';
import '../models/blockchain_ledger_models.dart';
import '../models/log_entry.dart';
import '../providers/trustchain_controller.dart';
import '../widgets/glass_card.dart';
import '../widgets/ledger_pqc_badges.dart';
import 'blockchain_details_page.dart';

class LogsPage extends StatelessWidget {
  const LogsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final timeFormat = DateFormat('HH:mm');

    return Consumer<TrustchainController>(
      builder: (context, controller, _) {
        final logs = controller.logsForLogsPage;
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
                        'Verification timeline',
                        style: textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Vehicle checks and ledger-backed events from your backend',
                        style: textTheme.bodyMedium?.copyWith(
                          color: TrustchainColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 14),
                      LedgerConsensusChip(controller: controller),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          PqcEnabledBadge(status: controller.pqcStatus),
                          TextButton.icon(
                            onPressed: () {
                              Navigator.of(context).push<void>(
                                MaterialPageRoute<void>(
                                  builder: (_) => const BlockchainDetailsPage(),
                                ),
                              );
                            },
                            icon: Icon(
                              Icons.account_tree_outlined,
                              size: 18,
                              color: TrustchainColors.neonCyan.withValues(alpha: 0.9),
                            ),
                            label: Text(
                              'Blockchain details',
                              style: textTheme.labelLarge?.copyWith(
                                color: TrustchainColors.neonCyan,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (controller.corporateLogsEndpointAvailable) ...[
                        const SizedBox(height: 12),
                        SegmentedButton<LogFeedTab>(
                          segments: const [
                            ButtonSegment<LogFeedTab>(
                              value: LogFeedTab.vehicle,
                              label: Text('Vehicle'),
                              icon: Icon(Icons.directions_car_outlined, size: 18),
                            ),
                            ButtonSegment<LogFeedTab>(
                              value: LogFeedTab.corporate,
                              label: Text('Corporate'),
                              icon: Icon(Icons.corporate_fare_outlined, size: 18),
                            ),
                          ],
                          selected: {controller.logFeedTab},
                          onSelectionChanged: (s) {
                            controller.setLogFeedTab(s.first);
                          },
                        ),
                        if (controller.logFeedTab == LogFeedTab.corporate &&
                            controller.corporateLogsMeta != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _corporateMetaLine(controller.corporateLogsMeta!),
                            style: textTheme.bodySmall?.copyWith(
                              color: TrustchainColors.textMuted,
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
              if (logs.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Text(
                      controller.logFeedTab == LogFeedTab.corporate
                          ? 'No corporate log lines yet'
                          : 'No log lines yet',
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
                    itemCount: logs.length,
                    separatorBuilder: (context, index) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final entry = logs[index];
                      return _LogEntryCard(
                        entry: entry,
                        timeFormat: timeFormat,
                        textTheme: textTheme,
                        onBlockRefTap: entry.blockRef == null
                            ? null
                            : () => _showBlockRefDialog(context, entry),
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

  static String _corporateMetaLine(CorporateLogsPayload meta) {
    final parts = <String>[];
    if (meta.networkHeight != null) {
      parts.add('Network height ${meta.networkHeight}');
    }
    if (meta.consensus != null) {
      parts.add(meta.consensus! ? 'consensus OK' : 'consensus diverged');
    }
    return parts.isEmpty ? '' : parts.join(' · ');
  }

  static void _showBlockRefDialog(BuildContext context, LogEntry entry) {
    final r = entry.blockRef;
    if (r == null) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Block reference'),
        content: SingleChildScrollView(
          child: SelectableText(
            'Type: ${r.label}\n'
            'Snippet: ${r.snippet}\n\n'
            'Full line:\n${entry.message}',
            style: Theme.of(ctx).textTheme.bodyMedium,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _LogEntryCard extends StatelessWidget {
  const _LogEntryCard({
    required this.entry,
    required this.timeFormat,
    required this.textTheme,
    this.onBlockRefTap,
  });

  final LogEntry entry;
  final DateFormat timeFormat;
  final TextTheme textTheme;
  final VoidCallback? onBlockRefTap;

  @override
  Widget build(BuildContext context) {
    final iconData = _icon(entry.level);
    final iconColor = _color(entry.level);
    final stamp = timeFormat.format(entry.at.toLocal());
    return GlassCard(
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 12,
      ),
      borderColor: iconColor.withValues(alpha: 0.25),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(iconData, color: iconColor, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Text.rich(
                  TextSpan(
                    style: textTheme.bodyMedium,
                    children: [
                      TextSpan(
                        text: '[$stamp] ',
                        style: const TextStyle(
                          color: TrustchainColors.neonCyan,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      TextSpan(
                        text: entry.messageBodyForDisplay,
                        style: const TextStyle(
                          color: TrustchainColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (onBlockRefTap != null && entry.blockRef != null)
                  ActionChip(
                    avatar: Icon(
                      entry.blockRef!.label == 'block'
                          ? Icons.view_in_ar_outlined
                          : Icons.link,
                      size: 18,
                      color: TrustchainColors.neonAmber,
                    ),
                    label: Text(
                      '${entry.blockRef!.label}: ${entry.blockRef!.snippet}',
                      style: textTheme.labelMedium?.copyWith(
                        color: TrustchainColors.neonAmber,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    backgroundColor: TrustchainColors.neonAmber.withValues(alpha: 0.12),
                    side: BorderSide(
                      color: TrustchainColors.neonAmber.withValues(alpha: 0.55),
                    ),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onPressed: onBlockRefTap,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  IconData _icon(LogLevel level) {
    switch (level) {
      case LogLevel.success:
        return Icons.check_circle_outline_rounded;
      case LogLevel.error:
        return Icons.error_outline_rounded;
      case LogLevel.info:
        return Icons.article_outlined;
    }
  }

  Color _color(LogLevel level) {
    switch (level) {
      case LogLevel.success:
        return TrustchainColors.neonGreen;
      case LogLevel.error:
        return TrustchainColors.neonRed;
      case LogLevel.info:
        return TrustchainColors.neonCyan;
    }
  }
}
