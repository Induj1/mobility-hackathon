import 'package:flutter/material.dart';

import '../core/theme_tokens.dart';
import '../providers/trustchain_controller.dart';
import 'glass_card.dart';
import 'neon_button.dart';

/// Surfaces OEM telemetry + quick commands from [backend1.md] when the backend exposes them.
class VehicleTelemetryCard extends StatelessWidget {
  const VehicleTelemetryCard({super.key, required this.controller});

  final TrustchainController controller;

  bool get _hasOemPayload =>
      controller.oemTelemetry != null ||
      controller.oemChargeSession != null ||
      controller.oemClimateDisplay != null ||
      controller.oemLocationDisplay != null ||
      controller.oemGarage.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    if (controller.usingMockData) {
      return const SizedBox.shrink();
    }

    final textTheme = Theme.of(context).textTheme;
    final vid = controller.state.vehicleId;

    return GlassCard(
      borderColor: TrustchainColors.borderSubtle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Vehicle controls',
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'Charge, AC, locks, and location update when your car reports new data.',
            style: textTheme.bodySmall?.copyWith(color: TrustchainColors.textMuted),
          ),
          if (!_hasOemPayload) ...[
            const SizedBox(height: 10),
            Text(
              'When your car service adds live data, battery, locks, and AC will show here automatically.',
              style: textTheme.bodySmall?.copyWith(
                color: TrustchainColors.textMuted,
                height: 1.35,
              ),
            ),
          ],
          if (_hasOemPayload) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (controller.oemTelemetry?.online != null)
                  _chip(
                    textTheme,
                    controller.oemTelemetry!.online! ? 'Online' : 'Offline',
                    controller.oemTelemetry!.online!
                        ? TrustchainColors.success
                        : TrustchainColors.textMuted,
                  ),
                if (controller.oemLocked != null)
                  _chip(
                    textTheme,
                    controller.oemLocked! ? 'Locked' : 'Unlocked',
                    controller.oemLocked!
                        ? TrustchainColors.success
                        : TrustchainColors.warning,
                  ),
                if (controller.oemSocPercent != null)
                  _chip(
                    textTheme,
                    'SoC ${controller.oemSocPercent}%',
                    TrustchainColors.accent,
                  ),
                if (controller.oemChargeSession?.charging == true)
                  _chip(textTheme, 'Charging', TrustchainColors.success),
                if (controller.oemClimateDisplay?.on == true)
                  _chip(textTheme, 'AC on', TrustchainColors.accent),
              ],
            ),
            if (controller.oemLocationDisplay?.label != null ||
                (controller.oemLocationDisplay?.lat != null &&
                    controller.oemLocationDisplay?.lng != null)) ...[
              const SizedBox(height: 8),
              Text(
                controller.oemLocationDisplay?.label ??
                    '${controller.oemLocationDisplay!.lat!.toStringAsFixed(4)}, '
                        '${controller.oemLocationDisplay!.lng!.toStringAsFixed(4)}',
                style: textTheme.bodySmall,
              ),
            ],
            if (controller.lastOemCommandNote != null) ...[
              const SizedBox(height: 6),
              Text(
                'Last command: ${controller.lastOemCommandNote}',
                style: textTheme.labelSmall?.copyWith(
                  color: TrustchainColors.textMuted,
                ),
              ),
            ],
          ],
          const SizedBox(height: 14),
          Text(
            'Shortcuts',
            style: textTheme.titleSmall?.copyWith(color: TrustchainColors.textMuted),
          ),
          const SizedBox(height: 4),
          Text(
            'Unlock: use the button on this card.',
            style: textTheme.bodySmall?.copyWith(color: TrustchainColors.textMuted),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              NeonButton(
                label: 'Lock',
                icon: Icons.lock_rounded,
                outlined: true,
                onPressed: () => _run(context, () async {
                  await controller.oemPostCommand(
                    'lock.set',
                    const {'locked': true},
                    sensitiveConfirmed: true,
                  );
                }),
              ),
              NeonButton(
                label: 'Unlock',
                icon: Icons.lock_open_rounded,
                onPressed: () => _run(context, () async {
                  await controller.oemPostCommand(
                    'lock.set',
                    const {'locked': false},
                    sensitiveConfirmed: true,
                  );
                }),
              ),
              NeonButton(
                label: 'AC on',
                icon: Icons.thermostat_rounded,
                onPressed: () => _run(context, () async {
                  await controller.oemPostCommand(
                    'climate.set',
                    const {'on': true, 'target_temp_c': 21.0},
                  );
                }),
              ),
              NeonButton(
                label: 'AC off',
                icon: Icons.mode_fan_off_outlined,
                outlined: true,
                onPressed: () => _run(context, () async {
                  await controller.oemPostCommand('climate.set', const {'on': false});
                }),
              ),
              NeonButton(
                label: 'Flash lights',
                icon: Icons.highlight_rounded,
                outlined: true,
                onPressed: () => _run(context, () async {
                  await controller.oemPostCommand('lights.flash', const {});
                }),
              ),
              NeonButton(
                label: 'Charge 80%',
                icon: Icons.battery_charging_full_rounded,
                onPressed: () => _run(context, () async {
                  await controller.oemSetChargeLimit(80);
                }),
              ),
              NeonButton(
                label: 'Load garage',
                icon: Icons.garage_outlined,
                outlined: true,
                onPressed: () => _run(context, controller.refreshOemGarage),
              ),
            ],
          ),
          if (controller.oemGarage.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Garage', style: textTheme.labelLarge),
            const SizedBox(height: 6),
            ...controller.oemGarage.map(
              (e) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(e.displayName ?? e.vehicleId),
                subtitle: Text('${e.vehicleId} · ${e.role ?? "—"}'),
                trailing: e.vehicleId == vid
                    ? const Icon(Icons.check_circle, color: TrustchainColors.success)
                    : TextButton(
                        onPressed: () => _run(
                          context,
                          () => controller.oemPostSessionVehicle(e.vehicleId),
                        ),
                        child: const Text('Select'),
                      ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _chip(TextTheme textTheme, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.55)),
        color: color.withValues(alpha: 0.1),
      ),
      child: Text(
        label,
        style: textTheme.labelMedium?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Future<void> _run(BuildContext context, Future<void> Function() action) async {
    try {
      await action();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('OEM request completed — refreshing')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    }
  }
}
