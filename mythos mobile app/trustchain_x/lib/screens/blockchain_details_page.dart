import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme_tokens.dart';
import '../providers/trustchain_controller.dart';

/// Loads optional blockchain introspection routes (`/blockchain/recent`, `/verify`, `/chain/...`).
class BlockchainDetailsPage extends StatefulWidget {
  const BlockchainDetailsPage({super.key});

  @override
  State<BlockchainDetailsPage> createState() => _BlockchainDetailsPageState();
}

class _BlockchainDetailsPageState extends State<BlockchainDetailsPage> {
  final _nodeCtrl = TextEditingController(text: '0');
  final _chainLimitCtrl = TextEditingController(text: '200');
  final _recentLimitCtrl = TextEditingController(text: '25');

  String _body = 'Choose an action below.';
  bool _busy = false;

  @override
  void dispose() {
    _nodeCtrl.dispose();
    _chainLimitCtrl.dispose();
    _recentLimitCtrl.dispose();
    super.dispose();
  }

  String _pretty(dynamic d) {
    if (d == null) return '(null — route may be HTTP 404.)';
    try {
      return const JsonEncoder.withIndent('  ').convert(d);
    } catch (_) {
      return d.toString();
    }
  }

  Future<void> _run(Future<dynamic> Function() fn) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final out = await fn();
      if (mounted) setState(() => _body = _pretty(out));
    } catch (e) {
      if (mounted) setState(() => _body = 'Error:\n$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final ctrl = context.read<TrustchainController>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Blockchain details'),
        backgroundColor: TrustchainColors.surface.withValues(alpha: 0.95),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          Text(
            'Optional routes from your backend. Defaults: node 0, recent limit 25, chain limit 200.',
            style: textTheme.bodyMedium?.copyWith(color: TrustchainColors.textMuted),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _nodeCtrl,
            decoration: const InputDecoration(
              labelText: 'Node id (for chain / verify-node)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _recentLimitCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Recent limit',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _chainLimitCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Chain limit',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonal(
                onPressed: _busy
                    ? null
                    : () => _run(() => ctrl.apiExplorerBlockchainRecent(
                          limit: int.tryParse(_recentLimitCtrl.text) ?? 25,
                        )),
                child: const Text('GET blockchain/recent'),
              ),
              FilledButton.tonal(
                onPressed: _busy
                    ? null
                    : () => _run(() => ctrl.apiExplorerBlockchainVerify()),
                child: const Text('GET blockchain/verify'),
              ),
              FilledButton.tonal(
                onPressed: _busy
                    ? null
                    : () => _run(() {
                          final id = _nodeCtrl.text.trim().isEmpty ? '0' : _nodeCtrl.text.trim();
                          return ctrl.apiExplorerBlockchainChain(
                            id,
                            limit: int.tryParse(_chainLimitCtrl.text) ?? 200,
                          );
                        }),
                child: const Text('GET blockchain/chain/{node}'),
              ),
              FilledButton.tonal(
                onPressed: _busy
                    ? null
                    : () => _run(() {
                          final id = _nodeCtrl.text.trim().isEmpty ? '0' : _nodeCtrl.text.trim();
                          return ctrl.apiExplorerBlockchainVerifyNode(id);
                        }),
                child: const Text('GET blockchain/verify/{node}'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text('Response', style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          DecoratedBox(
            decoration: BoxDecoration(
              color: TrustchainColors.surface.withValues(alpha: 0.75),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: TrustchainColors.neonCyan.withValues(alpha: 0.25),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: SelectableText(
                _body,
                style: textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                  height: 1.45,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
