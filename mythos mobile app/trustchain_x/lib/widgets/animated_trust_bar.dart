import 'package:flutter/material.dart';

import '../core/theme_tokens.dart';

class AnimatedTrustBar extends StatelessWidget {
  const AnimatedTrustBar({
    super.key,
    required this.trustScore,
    this.height = 10,
  });

  final int trustScore;
  final double height;

  @override
  Widget build(BuildContext context) {
    final clamped = trustScore.clamp(0, 100) / 100.0;
    final color = trustScore > 80
        ? TrustchainColors.success
        : trustScore >= 50
            ? TrustchainColors.warning
            : TrustchainColors.danger;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return TweenAnimationBuilder<double>(
          tween: Tween<double>(end: clamped),
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeOutCubic,
          builder: (context, value, _) {
            final fillWidth = width * value;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  height: height,
                  width: width,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: Colors.white.withValues(alpha: 0.08),
                    border: Border.all(
                      color: TrustchainColors.borderSubtle,
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: fillWidth.clamp(0, width),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: color.withValues(alpha: 0.95),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
