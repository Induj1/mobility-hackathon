import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme_tokens.dart';
import '../providers/trustchain_controller.dart';
import 'alerts_page.dart';
import 'home_page.dart';
import 'logs_page.dart';

class RootShell extends StatefulWidget {
  const RootShell({super.key});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> with TickerProviderStateMixin {
  int _index = 0;
  TrustchainController? _controller;
  late final AnimationController _threatPulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = context.read<TrustchainController>();
    if (!identical(_controller, next)) {
      _controller?.removeListener(_syncThreatPulse);
      _controller = next..addListener(_syncThreatPulse);
      _syncThreatPulse();
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_syncThreatPulse);
    _threatPulse.dispose();
    super.dispose();
  }

  void _syncThreatPulse() {
    final threat = _controller?.threatFlashActive ?? false;
    if (threat) {
      if (!_threatPulse.isAnimating) {
        _threatPulse.repeat(reverse: true);
      }
    } else {
      if (_threatPulse.isAnimating) {
        _threatPulse.stop();
      }
      _threatPulse.value = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> pages = [
      HomePage(),
      const AlertsPage(),
      const LogsPage(),
    ];

    return Consumer<TrustchainController>(
      builder: (context, controller, _) {
        return AnimatedBuilder(
          animation: _threatPulse,
          builder: (context, _) {
            final threat = controller.threatFlashActive;
            final pulse =
                threat ? Curves.easeInOut.transform(_threatPulse.value) : 0.0;

            return Scaffold(
              extendBody: true,
              body: Stack(
                children: [
                  Positioned.fill(child: pages[_index]),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 220),
                        opacity: pulse * 0.35,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: TrustchainColors.danger
                                  .withValues(alpha: 0.65),
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              bottomNavigationBar: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: TrustchainColors.surface.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(
                          color: TrustchainColors.borderSubtle,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.45),
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: NavigationBar(
                        height: 64,
                        backgroundColor: Colors.transparent,
                        surfaceTintColor: Colors.transparent,
                        elevation: 0,
                        indicatorColor:
                            TrustchainColors.accent.withValues(alpha: 0.18),
                        selectedIndex: _index,
                        onDestinationSelected: (value) =>
                            setState(() => _index = value),
                        destinations: const [
                          NavigationDestination(
                            icon: Icon(Icons.shield_outlined),
                            selectedIcon: Icon(Icons.shield_moon_rounded),
                            label: 'Home',
                          ),
                          NavigationDestination(
                            icon: Icon(Icons.notifications_active_outlined),
                            selectedIcon:
                                Icon(Icons.notifications_active_rounded),
                            label: 'Alerts',
                          ),
                          NavigationDestination(
                            icon: Icon(Icons.timeline_outlined),
                            selectedIcon: Icon(Icons.timeline_rounded),
                            label: 'Logs',
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
