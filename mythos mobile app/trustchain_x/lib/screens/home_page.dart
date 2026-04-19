import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/car_doors.dart';
import '../core/theme_tokens.dart';
import '../models/app_state.dart';
import '../models/vehicle_status.dart';
import '../nfc/nfc_companion.dart';
import '../providers/car_door_controller.dart';
import '../providers/companion_controller.dart';
import '../providers/trustchain_controller.dart';
import '../widgets/animated_trust_bar.dart';
import '../widgets/glass_card.dart';
import '../widgets/ledger_pqc_badges.dart';
import '../widgets/neon_button.dart';
import '../widgets/trust_breakdown_row.dart';
import '../widgets/vehicle_telemetry_card.dart';

class HomePage extends StatefulWidget {
  // ignore: prefer_const_constructors_in_immutables
  HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  /// 0 Overview, 1 Security, 2 Live (Nauto-style category row).
  int _segment = 0;

  static const List<String> _doorControlOrder = [
    'normal',
    'front-left',
    'front-right',
    'back-left',
    'back-right',
    'boot',
    'engine',
  ];

  static const List<String> _segmentLabels = [
    'Overview',
    'Security',
    'Live view',
  ];

  static const String _userFirstName = 'Induj';

  /// Local device time.
  String _timeOfDayGreeting() {
    final h = DateTime.now().hour;
    if (h >= 5 && h < 12) return 'Good morning';
    if (h >= 12 && h < 17) return 'Good afternoon';
    if (h >= 17 && h < 22) return 'Good evening';
    return 'Good night';
  }

  String _greetingLine() => '${_timeOfDayGreeting()}, $_userFirstName';

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Consumer3<CompanionController, TrustchainController, CarDoorController>(
      builder: (context, companion, controller, doors, _) {
        final state = controller.state;
        final statusLabel = _statusLabel(state.vehicleStatus);
        final statusColor = _statusColor(state.vehicleStatus);
        final breakdown = trustBreakdownFor(state.vehicleStatus, state.trustScore);
        final timeFormat = DateFormat('MMM d, h:mm a');

        return RefreshIndicator(
          color: TrustchainColors.accent,
          onRefresh: controller.refresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _companionVehicleCard(context, textTheme, companion),
                        const SizedBox(height: 24),
                        _nautoHeader(context, textTheme, state.vehicleId),
                        const SizedBox(height: 28),
                        Text(
                          _greetingLine(),
                          style: textTheme.headlineLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            height: 1.05,
                            letterSpacing: -0.8,
                            fontSize: 34,
                            color: TrustchainColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 24),
                        _segmentChips(textTheme),
                        const SizedBox(height: 24),
                        if (_segment == 0)
                          _buildOverview(
                            context,
                            textTheme,
                            controller,
                            doors,
                            state,
                            statusLabel,
                            statusColor,
                          ),
                        if (_segment == 1)
                          _buildSecurity(
                            context,
                            textTheme,
                            controller,
                            state,
                            statusLabel,
                            statusColor,
                            breakdown,
                            timeFormat,
                          ),
                        if (_segment == 2)
                          _carLiveCard(context, textTheme, controller, doors),
                        const SizedBox(height: 20),
                        VehicleTelemetryCard(controller: controller),
                        const SizedBox(height: 100),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _nautoHeader(BuildContext context, TextTheme textTheme, String vehicleId) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Hi,',
                style: textTheme.bodyMedium?.copyWith(
                  color: TrustchainColors.textMuted,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                _userFirstName,
                style: textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          flex: 3,
          child: Center(
            child: Text(
              'Trustchain',
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
          ),
        ),
        Expanded(
          flex: 2,
          child: Align(
            alignment: Alignment.centerRight,
            child: Material(
              color: TrustchainColors.surfaceElevated,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _openSearchSheet(context),
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Icon(
                    Icons.search_rounded,
                    size: 22,
                    color: TrustchainColors.textPrimary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _companionVehicleCard(
    BuildContext context,
    TextTheme textTheme,
    CompanionController companion,
  ) {
    if (!companion.bootstrapDone) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Center(
          child: CircularProgressIndicator(color: TrustchainColors.accent),
        ),
      );
    }
    if (companion.bootstrapError != null) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: TrustchainColors.danger.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: TrustchainColors.danger.withValues(alpha: 0.4)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'Could not load /nfc/status:\n${companion.bootstrapError}',
            style: textTheme.bodySmall?.copyWith(
              color: TrustchainColors.danger,
              height: 1.35,
            ),
          ),
        ),
      );
    }

    if (companion.showPendingOta) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: TrustchainColors.warning.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: TrustchainColors.warning.withValues(alpha: 0.45)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '⚠️  FIRMWARE UPDATE PENDING APPROVAL',
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: TrustchainColors.warning,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Version ${companion.pendingVersionLine()} · ${companion.pendingScenarioLine()}',
                style: textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Text(
                companion.pendingChangelogLine(),
                style: textTheme.bodySmall?.copyWith(
                  color: TrustchainColors.textMuted,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 18),
              NeonButton(
                label: 'SCAN NFC TO APPROVE UPDATE',
                icon: Icons.nfc_rounded,
                onPressed: () => runCompanionNfcScan(context, companion),
              ),
              const SizedBox(height: 8),
              Center(child: _simulateNfcButton(context, companion)),
            ],
          ),
        ),
      );
    }

    if (companion.showUnlockedHome) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: TrustchainColors.success.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: TrustchainColors.success.withValues(alpha: 0.35)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '✅ VEHICLE UNLOCKED',
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: TrustchainColors.success,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                companion.vehicleId,
                style: textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              Text(
                'No pending updates',
                style: textTheme.bodyMedium?.copyWith(color: TrustchainColors.textMuted),
              ),
              const SizedBox(height: 12),
              Center(child: _simulateNfcButton(context, companion)),
            ],
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: TrustchainColors.surfaceElevated,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: TrustchainColors.borderSubtle),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '🔒 VEHICLE LOCKED',
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: TrustchainColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              companion.vehicleId,
              style: textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 18),
            NeonButton(
              label: 'SCAN NFC TO UNLOCK',
              icon: Icons.nfc_rounded,
              onPressed: () => runCompanionNfcScan(context, companion),
            ),
            const SizedBox(height: 8),
            Center(child: _simulateNfcButton(context, companion)),
          ],
        ),
      ),
    );
  }

  Widget _simulateNfcButton(BuildContext context, CompanionController companion) {
    return TextButton(
      onPressed: () => _simulateCompanionNfcScan(context, companion),
      child: Text(
        'SIMULATE NFC SCAN',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: TrustchainColors.textMuted,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
      ),
    );
  }

  Future<void> _simulateCompanionNfcScan(
    BuildContext context,
    CompanionController companion,
  ) async {
    try {
      await companion.postNfcScan();
      if (!context.mounted) return;
      final msg = companion.toastMessage ?? 'POST /nfc/scan OK';
      companion.clearToast();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  void _openSearchSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: TrustchainColors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Search',
              style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'Find alerts and logs from here in a future update.',
              style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                    color: TrustchainColors.textMuted,
                  ),
            ),
            const SizedBox(height: 20),
            TextField(
              decoration: InputDecoration(
                hintText: 'Try “update” or “door”…',
                filled: true,
                fillColor: TrustchainColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _segmentChips(TextTheme textTheme) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < _segmentLabels.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => setState(() => _segment = i),
                borderRadius: BorderRadius.circular(999),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: _segment == i
                        ? TrustchainColors.accent.withValues(alpha: 0.2)
                        : TrustchainColors.surfaceElevated,
                    border: Border.all(
                      color: _segment == i
                          ? TrustchainColors.accent.withValues(alpha: 0.65)
                          : TrustchainColors.borderSubtle,
                    ),
                  ),
                  child: Text(
                    _segmentLabels[i],
                    style: textTheme.labelLarge?.copyWith(
                      fontWeight: _segment == i ? FontWeight.w700 : FontWeight.w500,
                      color: _segment == i
                          ? TrustchainColors.textPrimary
                          : TrustchainColors.textMuted,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOverview(
    BuildContext context,
    TextTheme textTheme,
    TrustchainController controller,
    CarDoorController doors,
    AppState state,
    String statusLabel,
    Color statusColor,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heroVehicleCard(
          context,
          textTheme,
          controller,
          doors,
          state,
          statusLabel,
          statusColor,
        ),
        const SizedBox(height: 20),
        if (state.ota != null && state.ota!.status != VehicleOtaStage.unknown) ...[
          Text(
            'Update progress',
            style: textTheme.labelLarge?.copyWith(
              color: TrustchainColors.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in <VehicleOtaStage>[
                VehicleOtaStage.idle,
                VehicleOtaStage.queued,
                VehicleOtaStage.installed,
                VehicleOtaStage.blocked,
              ])
                _OtaStageChip(
                  label: _otaStatusLabel(s),
                  active: state.ota!.status == s,
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        if (controller.hasPendingOtaUpdate) ...[
          DecoratedBox(
            decoration: BoxDecoration(
              color: TrustchainColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: TrustchainColors.accent.withValues(alpha: 0.45)),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
              child: Row(
                children: [
                  Icon(Icons.system_update_rounded, color: TrustchainColors.accent, size: 26),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Firmware update ready — download, validate, and install.',
                      style: textTheme.bodySmall?.copyWith(
                        color: TrustchainColors.textPrimary,
                        height: 1.35,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Dismiss',
                    onPressed: controller.clearPendingOta,
                    icon: const Icon(Icons.close_rounded, color: TrustchainColors.textMuted),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],
        Row(
          children: [
            Expanded(
              child: NeonButton(
                label: 'Check for updates',
                icon: Icons.system_update_alt_rounded,
                onPressed: state.isRefreshing || controller.otaPipelineBusy
                    ? null
                    : () => _runCheckForUpdates(context, controller),
              ),
            ),
          ],
        ),
        if (controller.hasPendingOtaUpdate) ...[
          const SizedBox(height: 10),
          NeonButton(
            label: controller.otaPipelineBusy
                ? 'Installing…'
                : 'Download, validate & install',
            icon: Icons.download_done_rounded,
            onPressed: state.isRefreshing || controller.otaPipelineBusy
                ? null
                : () => _runInstallPendingOta(context, controller),
          ),
        ],
        const SizedBox(height: 6),
        Text(
          'Updates: check with the server, download the package, run validation, then report.',
          style: textTheme.bodySmall?.copyWith(color: TrustchainColors.textMuted),
        ),
        const SizedBox(height: 12),
        NeonButton(
          label: 'Refresh status',
          icon: Icons.refresh_rounded,
          outlined: true,
          onPressed: state.isRefreshing ? null : () => controller.refresh(),
        ),
      ],
    );
  }

  Widget _heroVehicleCard(
    BuildContext context,
    TextTheme textTheme,
    TrustchainController controller,
    CarDoorController doors,
    AppState state,
    String statusLabel,
    Color statusColor,
  ) {
    final d = doors.door;
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: TrustchainColors.surfaceElevated,
          border: Border.all(color: TrustchainColors.borderSubtle),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 28,
              offset: const Offset(0, 16),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 210,
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(
                      color: TrustchainColors.surface,
                      child: Transform.translate(
                        offset: const Offset(0, -18),
                        child: Image.network(
                          carImageUrl(d),
                          headers: kNgrokBrowserHeaders,
                          fit: BoxFit.contain,
                          alignment: Alignment.bottomCenter,
                          errorBuilder: (context, error, stackTrace) => Center(
                            child: Icon(
                              Icons.directions_car_rounded,
                              size: 72,
                              color: TrustchainColors.textMuted.withValues(alpha: 0.5),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 100,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              TrustchainColors.background.withValues(alpha: 0.92),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (d != 'normal')
                      Positioned(
                        top: 14,
                        left: 14,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: TrustchainColors.background.withValues(alpha: 0.75),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: TrustchainColors.accent.withValues(alpha: 0.5),
                            ),
                          ),
                          child: Text(
                            statusLabel,
                            style: textTheme.labelMedium?.copyWith(
                              color: TrustchainColors.accent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          statusLabel,
                          style: textTheme.labelMedium?.copyWith(
                            color: statusColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        InkWell(
                          onTap: () => _showVehicleIdDialog(context, controller, state.vehicleId),
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  state.vehicleId,
                                  style: textTheme.headlineSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(
                                  Icons.edit_outlined,
                                  size: 20,
                                  color: TrustchainColors.textMuted,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'Trust',
                        style: textTheme.labelMedium?.copyWith(
                          color: TrustchainColors.textMuted,
                        ),
                      ),
                      Text(
                        '${state.trustScore}%',
                        style: textTheme.headlineSmall?.copyWith(
                          color: TrustchainColors.accent,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
              child: Row(
                children: [
                  Expanded(
                    child: NeonButton(
                      label: 'Vehicle ID',
                      icon: Icons.badge_outlined,
                      onPressed: () => _showVehicleIdDialog(context, controller, state.vehicleId),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Material(
                    color: TrustchainColors.surface,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => controller.toggleSafeMode(),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Icon(
                          controller.state.safeMode
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: controller.state.safeMode
                              ? TrustchainColors.accent
                              : TrustchainColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSecurity(
    BuildContext context,
    TextTheme textTheme,
    TrustchainController controller,
    AppState state,
    String statusLabel,
    Color statusColor,
    TrustBreakdown breakdown,
    DateFormat timeFormat,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (state.safeMode)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                color: TrustchainColors.warning.withValues(alpha: 0.12),
                border: Border.all(
                  color: TrustchainColors.warning.withValues(alpha: 0.45),
                ),
              ),
              child: Text(
                'Safe mode on',
                style: textTheme.labelMedium?.copyWith(
                  color: TrustchainColors.warning,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            LedgerConsensusChip(controller: controller, compact: true),
            PqcEnabledBadge(status: controller.pqcStatus),
          ],
        ),
        const SizedBox(height: 16),
        if (state.dataSourceNotice != null) ...[
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: TrustchainColors.warning.withValues(alpha: 0.1),
              border: Border.all(
                color: TrustchainColors.warning.withValues(alpha: 0.35),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    color: TrustchainColors.warning,
                    size: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      state.dataSourceNotice!,
                      style: textTheme.bodySmall?.copyWith(
                        color: TrustchainColors.textPrimary,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
        GlassCard(
          borderRadius: 22,
          borderColor: statusColor.withValues(alpha: 0.35),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: statusColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    statusLabel,
                    style: textTheme.titleMedium?.copyWith(
                      color: statusColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _kv('Vehicle ID', state.vehicleId, textTheme),
              const SizedBox(height: 8),
              _kv('Firmware', state.currentVersion, textTheme),
              const SizedBox(height: 8),
              _kv(
                'Last update',
                state.lastUpdate != null
                    ? timeFormat.format(state.lastUpdate!.toLocal())
                    : '—',
                textTheme,
              ),
              if (state.lastError != null) ...[
                const SizedBox(height: 12),
                Text(
                  state.lastError!,
                  style: textTheme.bodySmall?.copyWith(
                    color: TrustchainColors.danger,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        GlassCard(
          borderRadius: 22,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'Trust score',
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${state.trustScore}%',
                    style: textTheme.titleMedium?.copyWith(
                      color: TrustchainColors.success,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              AnimatedTrustBar(trustScore: state.trustScore),
              const SizedBox(height: 16),
              TrustBreakdownList(breakdown: breakdown),
            ],
          ),
        ),
        const SizedBox(height: 16),
        NeonButton(
          label: 'Set vehicle ID',
          icon: Icons.badge_outlined,
          onPressed: () => _showVehicleIdDialog(context, controller, state.vehicleId),
        ),
        const SizedBox(height: 10),
        NeonButton(
          label: 'Refresh status',
          icon: Icons.refresh_rounded,
          outlined: true,
          onPressed: state.isRefreshing ? null : () => controller.refresh(),
        ),
        const SizedBox(height: 10),
        NeonButton(
          label: state.safeMode ? 'Turn off safe mode' : 'Turn on safe mode',
          icon: Icons.health_and_safety_rounded,
          accent: TrustchainColors.warning,
          outlined: true,
          onPressed: () => controller.toggleSafeMode(),
        ),
      ],
    );
  }

  Widget _carLiveCard(
    BuildContext context,
    TextTheme textTheme,
    TrustchainController chain,
    CarDoorController doors,
  ) {
    final d = doors.door;
    return GlassCard(
      borderRadius: 22,
      borderColor: TrustchainColors.borderSubtle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Live view',
            style: textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Updates when your car sends a new image.',
            style: textTheme.bodySmall?.copyWith(
              color: TrustchainColors.textMuted,
            ),
          ),
          const SizedBox(height: 12),
          AspectRatio(
            aspectRatio: 16 / 10,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: TrustchainColors.surface.withValues(alpha: 0.9),
                    child: Image.network(
                      carImageUrl(d),
                      headers: kNgrokBrowserHeaders,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) => Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            'Could not load vehicle image.\nCheck network and static route.',
                            textAlign: TextAlign.center,
                            style: textTheme.bodySmall?.copyWith(
                              color: TrustchainColors.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (d != 'normal')
                    Align(
                      alignment: Alignment.topCenter,
                      child: Container(
                        margin: const EdgeInsets.all(8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: TrustchainColors.accent.withValues(alpha: 0.85),
                            width: 1.5,
                          ),
                          borderRadius: BorderRadius.circular(10),
                          color: TrustchainColors.background.withValues(alpha: 0.9),
                        ),
                        child: Text(
                          '${d.toUpperCase().replaceAll('-', ' ')} open',
                          style: textTheme.labelMedium?.copyWith(
                            color: TrustchainColors.accent,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.sensor_door_outlined,
                size: 22,
                color: TrustchainColors.textMuted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Doors',
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: TrustchainColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Tap to open or close.',
                      style: textTheme.bodySmall?.copyWith(
                        color: TrustchainColors.textMuted,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final door in _doorControlOrder)
                _DoorControlChip(
                  door: door,
                  label: _carDoorButtonLabel(door),
                  active: d == door,
                  onPressed: () => _postDemoDoor(context, chain, door),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static String _carDoorButtonLabel(String door) {
    return switch (door) {
      'normal' => 'All closed',
      'front-left' => 'Front left',
      'front-right' => 'Front right',
      'back-left' => 'Back left',
      'back-right' => 'Back right',
      'boot' => 'Trunk',
      'engine' => 'Hood',
      _ => door,
    };
  }

  Future<void> _postDemoDoor(
    BuildContext context,
    TrustchainController chain,
    String door,
  ) async {
    try {
      final r = await chain.postDemoCarDoor(door);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Door ${r.door} · ${r.clients} viewer(s)'),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    }
  }

  Widget _kv(String k, String v, TextTheme theme) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(
            k,
            style: theme.bodySmall?.copyWith(color: TrustchainColors.textMuted),
          ),
        ),
        Expanded(
          child: Text(
            v,
            style: theme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  String _statusLabel(VehicleSecurityStatus status) {
    switch (status) {
      case VehicleSecurityStatus.secure:
        return 'Secure';
      case VehicleSecurityStatus.threat:
        return 'Attention needed';
      case VehicleSecurityStatus.verifying:
        return 'Checking…';
      case VehicleSecurityStatus.unknown:
        return 'Connecting…';
    }
  }

  Color _statusColor(VehicleSecurityStatus status) {
    switch (status) {
      case VehicleSecurityStatus.secure:
        return TrustchainColors.success;
      case VehicleSecurityStatus.threat:
        return TrustchainColors.danger;
      case VehicleSecurityStatus.verifying:
        return TrustchainColors.warning;
      case VehicleSecurityStatus.unknown:
        return TrustchainColors.textMuted;
    }
  }

  String _otaStatusLabel(VehicleOtaStage stage) {
    switch (stage) {
      case VehicleOtaStage.idle:
        return 'Idle';
      case VehicleOtaStage.queued:
        return 'Queued';
      case VehicleOtaStage.installed:
        return 'Installed';
      case VehicleOtaStage.blocked:
        return 'Blocked';
      case VehicleOtaStage.unknown:
        return 'Unknown';
    }
  }

  Future<void> _runCheckForUpdates(
    BuildContext context,
    TrustchainController controller,
  ) async {
    try {
      await controller.checkForUpdates();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Update check completed.')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    }
  }

  Future<void> _runInstallPendingOta(
    BuildContext context,
    TrustchainController controller,
  ) async {
    try {
      await controller.installPendingOta();
      if (!context.mounted) return;
      final err = controller.state.lastError;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            err == null
                ? 'Update installed and reported successfully.'
                : 'Update blocked: $err',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    }
  }

  void _showVehicleIdDialog(
    BuildContext context,
    TrustchainController controller,
    String currentId,
  ) {
    final ctrl = TextEditingController(text: currentId);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: TrustchainColors.surfaceElevated,
        title: Text(
          'Vehicle ID',
          style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            hintText: 'VH-001',
            border: OutlineInputBorder(),
          ),
          textCapitalization: TextCapitalization.characters,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              controller.setVehicleId(ctrl.text);
              Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ).then((_) => ctrl.dispose());
  }
}

class _OtaStageChip extends StatelessWidget {
  const _OtaStageChip({required this.label, required this.active});

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: active
            ? TrustchainColors.accent.withValues(alpha: 0.22)
            : TrustchainColors.surface,
        border: Border.all(
          color: active
              ? TrustchainColors.accent.withValues(alpha: 0.55)
              : TrustchainColors.borderSubtle,
        ),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active
                  ? TrustchainColors.textPrimary
                  : TrustchainColors.textMuted,
            ),
      ),
    );
  }
}

class _DoorControlChip extends StatelessWidget {
  const _DoorControlChip({
    required this.door,
    required this.label,
    required this.active,
    required this.onPressed,
  });

  final String door;
  final String label;
  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final fg = active ? Colors.white : TrustchainColors.textPrimary;
    return Tooltip(
      message: door,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(14),
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: active
                  ? TrustchainColors.accent
                  : TrustchainColors.surface,
              border: Border.all(
                color: active
                    ? TrustchainColors.accent
                    : TrustchainColors.borderSubtle,
              ),
            ),
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.1,
                  ),
            ),
          ),
        ),
      ),
    );
  }
}
