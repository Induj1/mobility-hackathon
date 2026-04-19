import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/car_doors.dart';
import '../core/theme_tokens.dart';
import '../models/blockchain_ledger_models.dart';
import '../models/log_entry.dart';
import '../models/security_alert.dart';
import '../models/vehicle_status.dart';
import '../providers/trustchain_controller.dart';
import '../widgets/glass_card.dart';
import '../widgets/neon_button.dart';

/// Invokes every HTTP route the app supports and shows raw / structured results.
class ApiExplorerPage extends StatefulWidget {
  const ApiExplorerPage({super.key});

  @override
  State<ApiExplorerPage> createState() => _ApiExplorerPageState();
}

class _ApiExplorerPageState extends State<ApiExplorerPage> {
  final _nodeIdCtrl = TextEditingController(text: '0');
  final _chainLimitCtrl = TextEditingController(text: '200');
  final _recentLimitCtrl = TextEditingController(text: '25');
  final _vehicleIdCtrl = TextEditingController(text: 'VH-001');
  final _doorCtrl = TextEditingController(text: 'front-left');

  String _output = 'Tap a button to call an endpoint.';
  bool _busy = false;

  @override
  void dispose() {
    _nodeIdCtrl.dispose();
    _chainLimitCtrl.dispose();
    _recentLimitCtrl.dispose();
    _vehicleIdCtrl.dispose();
    _doorCtrl.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() body) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await body();
    } catch (e) {
      if (mounted) {
        setState(() => _output = 'Error:\n$e');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _setOut(String s) => setState(() => _output = s);

  static String _pretty(dynamic data) {
    if (data == null) return '(null — often means HTTP 404 for optional routes.)';
    try {
      return const JsonEncoder.withIndent('  ').convert(data);
    } catch (_) {
      return data.toString();
    }
  }

  static Map<String, dynamic> _vehicleMap(VehicleStatusPayload v) {
    return {
      'vehicle_id': v.vehicleId,
      'status': v.status.name,
      'current_version': v.currentVersion,
      'trust_score': v.trustScore,
      'last_update': v.lastUpdate?.toIso8601String(),
      'ota': v.ota == null
          ? null
          : {
              'status': v.ota!.status.name,
              'package_id': v.ota!.packageId,
              'package_version': v.ota!.packageVersion,
              'package': v.ota!.package,
            },
    };
  }

  static List<Map<String, dynamic>> _logsMaps(List<LogEntry> logs) {
    return [
      for (final e in logs)
        {
          'message': e.message,
          'at': e.at.toIso8601String(),
          'level': e.level.name,
          if (e.blockRef != null)
            'block_ref': {
              'label': e.blockRef!.label,
              'snippet': e.blockRef!.snippet,
            },
        },
    ];
  }

  static List<Map<String, dynamic>> _alertsMaps(List<SecurityAlert> alerts) {
    return [
      for (final a in alerts)
        {
          'id': a.id,
          'title': a.title,
          'vehicle_id': a.vehicleId,
          'at': a.at.toIso8601String(),
          'severity': a.severity.name,
          'detail': a.detail,
          'source': a.source.name,
        },
    ];
  }

  static Map<String, dynamic>? _blockchainStatusMap(BlockchainStatusPayload? s) {
    if (s == null) return null;
    return {
      'consensus': s.consensus,
      'network_height': s.networkHeight,
      'raw': s.raw,
    };
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final ctrl = context.watch<TrustchainController>();

    return RefreshIndicator(
      color: TrustchainColors.neonCyan,
      onRefresh: () async => ctrl.refresh(),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 56, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                    Text(
                      'Live API explorer',
                      style: textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Calls every supported route against ${ctrl.state.vehicleId} / your base URL. '
                      'Responses appear below.',
                      style: textTheme.bodyMedium?.copyWith(
                        color: TrustchainColors.textMuted,
                      ),
                    ),
                    if (ctrl.usingMockData) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Demo / mock mode: Home polling uses embedded data, but these buttons still hit the network when you tap them.',
                        style: textTheme.bodySmall?.copyWith(
                          color: TrustchainColors.neonAmber,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    _sectionTitle(textTheme, 'Developer feed (optional)'),
                    _wrapButtons([
                      _mini(
                        'GET dashboard/api/events',
                        () => _run(() async {
                          final d = await ctrl.fetchDashboardEvents();
                          _setOut(_pretty(d));
                        }),
                      ),
                      _mini(
                        'GET dashboard/api/stats',
                        () => _run(() async {
                          final d = await ctrl.fetchDashboardStats();
                          _setOut(_pretty(d));
                        }),
                      ),
                    ]),
                    const SizedBox(height: 20),
                    _sectionTitle(textTheme, 'Blockchain'),
                    _wrapButtons([
                      _mini(
                        'GET blockchain/status',
                        () => _run(() async {
                          final s = await ctrl.apiExplorerBlockchainStatus();
                          _setOut(_pretty(_blockchainStatusMap(s)));
                        }),
                      ),
                      _mini(
                        'GET blockchain/verify',
                        () => _run(() async {
                          final d = await ctrl.apiExplorerBlockchainVerify();
                          _setOut(_pretty(d));
                        }),
                      ),
                      _mini(
                        'GET blockchain/verify/{node}',
                        () => _run(() async {
                          final id = _nodeIdCtrl.text.trim().isEmpty
                              ? '0'
                              : _nodeIdCtrl.text.trim();
                          final d = await ctrl.apiExplorerBlockchainVerifyNode(id);
                          _setOut(_pretty(d));
                        }),
                      ),
                      _mini(
                        'GET blockchain/chain/{node}',
                        () => _run(() async {
                          final id = _nodeIdCtrl.text.trim().isEmpty
                              ? '0'
                              : _nodeIdCtrl.text.trim();
                          final lim =
                              int.tryParse(_chainLimitCtrl.text.trim()) ?? 200;
                          final d =
                              await ctrl.apiExplorerBlockchainChain(id, limit: lim);
                          _setOut(_pretty(d));
                        }),
                      ),
                      _mini(
                        'GET blockchain/recent',
                        () => _run(() async {
                          final lim =
                              int.tryParse(_recentLimitCtrl.text.trim()) ?? 25;
                          final d =
                              await ctrl.apiExplorerBlockchainRecent(limit: lim);
                          _setOut(_pretty(d));
                        }),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    _fieldRow(
                      context,
                      label: 'Node id',
                      controller: _nodeIdCtrl,
                      hint: 'e.g. 0',
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _fieldRow(
                            context,
                            label: 'Chain limit',
                            controller: _chainLimitCtrl,
                            hint: '200',
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _fieldRow(
                            context,
                            label: 'Recent limit',
                            controller: _recentLimitCtrl,
                            hint: '25',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _sectionTitle(textTheme, 'Core REST (same as Home / tabs)'),
                    _wrapButtons([
                      _mini(
                        'GET vehicle-status',
                        () => _run(() async {
                          final v = await ctrl.apiExplorerVehicleStatus();
                          _setOut(_pretty(_vehicleMap(v)));
                        }),
                      ),
                      _mini(
                        'GET logs',
                        () => _run(() async {
                          final logs = await ctrl.apiExplorerLogs();
                          _setOut(_pretty(_logsMaps(logs)));
                        }),
                      ),
                      _mini(
                        'GET alerts',
                        () => _run(() async {
                          final a = await ctrl.apiExplorerAlerts();
                          _setOut(_pretty(_alertsMaps(a)));
                        }),
                      ),
                    ]),
                    const SizedBox(height: 20),
                    _sectionTitle(textTheme, 'Corporate'),
                    _wrapButtons([
                      _mini(
                        'GET corporate/api/logs',
                        () => _run(() async {
                          final fresh = await ctrl.apiExplorerCorporateLogs();
                          if (fresh == null) {
                            _setOut('(null — HTTP 404 or empty)');
                          } else {
                            _setOut(_pretty({
                              'network_height': fresh.networkHeight,
                              'consensus': fresh.consensus,
                              'logs': _logsMaps(fresh.logs),
                            }));
                          }
                        }),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    _fieldRow(
                      context,
                      label: 'Vehicle id (OEM / snapshot routes)',
                      controller: _vehicleIdCtrl,
                      hint: 'VH-001',
                    ),
                    const SizedBox(height: 20),
                    _sectionTitle(textTheme, 'Simulate & updates'),
                    _wrapButtons([
                      _mini(
                        'POST simulate-attack',
                        () => _run(() async {
                          if (ctrl.usingMockData) {
                            _setOut('Skipped — demo/mock mode.');
                            return;
                          }
                          await ctrl.simulateAttack();
                          _setOut('simulate-attack OK — refreshed state.');
                          await ctrl.refresh();
                        }),
                      ),
                      _mini(
                        'POST simulate-safe-update',
                        () => _run(() async {
                          if (ctrl.usingMockData) {
                            _setOut('Skipped — demo/mock mode.');
                            return;
                          }
                          await ctrl.simulateSafeUpdate();
                          _setOut('simulate-safe-update OK — refreshed state.');
                          await ctrl.refresh();
                        }),
                      ),
                      _mini(
                        'POST updates/check',
                        () => _run(() async {
                          await ctrl.apiExplorerPostUpdateCheck();
                          _setOut('updates/check OK — refreshed state.');
                          await ctrl.refresh();
                        }),
                      ),
                    ]),
                    const SizedBox(height: 20),
                    _sectionTitle(textTheme, 'OEM vehicle APIs (backend1.md)'),
                    Text(
                      'Uses vehicle id from the field above.',
                      style: textTheme.bodySmall?.copyWith(
                        color: TrustchainColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _wrapButtons([
                      _mini(
                        'GET vehicles (garage)',
                        () => _run(() async {
                          final g = await ctrl.apiExplorerVehiclesGarage();
                          if (g == null) {
                            _setOut('(null — all paths 404)');
                          } else {
                            _setOut(_pretty([
                              for (final e in g)
                                {
                                  'vehicle_id': e.vehicleId,
                                  'display_name': e.displayName,
                                  'role': e.role,
                                },
                            ]));
                          }
                        }),
                      ),
                      _mini(
                        'GET snapshot',
                        () => _run(() async {
                          final v = await ctrl.apiExplorerVehicleSnapshot(
                            _vehicleIdCtrl.text,
                          );
                          if (v == null) {
                            _setOut('(null — snapshot not implemented)');
                          } else {
                            _setOut(_pretty({
                              ..._vehicleMap(v),
                              'has_telemetry': v.telemetry != null,
                            }));
                          }
                        }),
                      ),
                      _mini(
                        'GET charge/session',
                        () => _run(() async {
                          final s = await ctrl.apiExplorerChargeSession(
                            _vehicleIdCtrl.text,
                          );
                          _setOut(_pretty(s?.toJson()));
                        }),
                      ),
                      _mini(
                        'GET climate',
                        () => _run(() async {
                          final c = await ctrl.apiExplorerClimateGet(
                            _vehicleIdCtrl.text,
                          );
                          _setOut(_pretty(c?.toJson()));
                        }),
                      ),
                      _mini(
                        'GET location',
                        () => _run(() async {
                          final loc = await ctrl.apiExplorerVehicleLocation(
                            _vehicleIdCtrl.text,
                          );
                          _setOut(_pretty(loc?.toJson()));
                        }),
                      ),
                      _mini(
                        'POST command lights.flash',
                        () => _run(() async {
                          if (ctrl.usingMockData) {
                            _setOut('Skipped — demo/mock mode.');
                            return;
                          }
                          final r = await ctrl.apiExplorerPostVehicleCommand(
                            _vehicleIdCtrl.text,
                            'lights.flash',
                            const <String, dynamic>{},
                          );
                          _setOut(_pretty({
                            'command_id': r.commandId,
                            'status': r.status,
                            'type': r.type,
                          }));
                          await ctrl.refresh();
                        }),
                      ),
                    ]),
                    const SizedBox(height: 20),
                    _sectionTitle(textTheme, 'Demo car door POST'),
                    const SizedBox(height: 8),
                    _fieldRow(
                      context,
                      label: 'Door id',
                      controller: _doorCtrl,
                      hint: kValidCarDoors.join(', '),
                    ),
                    const SizedBox(height: 8),
                    NeonButton(
                      label: 'POST demo/car-door/{door}',
                      icon: Icons.sensor_door_outlined,
                      accent: TrustchainColors.neonAmber,
                      expanded: true,
                      onPressed: _busy
                          ? null
                          : () => _run(() async {
                                final door = _doorCtrl.text.trim();
                                final r = await ctrl.postDemoCarDoor(door);
                                _setOut(_pretty({'door': r.door, 'clients': r.clients}));
                              }),
                    ),
                    const SizedBox(height: 24),
                    _sectionTitle(textTheme, 'Last response'),
                    const SizedBox(height: 8),
                    GlassCard(
                      borderColor: TrustchainColors.neonCyan.withValues(alpha: 0.2),
                      padding: const EdgeInsets.all(14),
                      child: SelectableText(
                        _output,
                        style: textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                          height: 1.4,
                          color: TrustchainColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 120),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(TextTheme textTheme, String title) {
    return Text(
      title,
      style: textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
        color: TrustchainColors.textPrimary,
      ),
    );
  }

  Widget _wrapButtons(List<Widget> children) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: children,
    );
  }

  Widget _mini(String label, VoidCallback onTap) {
    return Opacity(
      opacity: _busy ? 0.45 : 1,
      child: FilledButton.tonal(
        onPressed: _busy ? null : onTap,
        child: Text(label, style: const TextStyle(fontSize: 12)),
      ),
    );
  }

  Widget _fieldRow(
    BuildContext context, {
    required String label,
    required TextEditingController controller,
    required String hint,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: TrustchainColors.textMuted,
              ),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: controller,
          style: const TextStyle(fontSize: 14),
          decoration: InputDecoration(
            hintText: hint,
            isDense: true,
            filled: true,
            fillColor: TrustchainColors.surface.withValues(alpha: 0.65),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(
                color: TrustchainColors.neonCyan.withValues(alpha: 0.35),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
