import 'package:flutter/material.dart';

import '../core/theme_tokens.dart';

/// Primary action button — flat, high-contrast; name kept for compatibility.
class NeonButton extends StatefulWidget {
  const NeonButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.accent = TrustchainColors.accent,
    this.expanded = true,
    /// Muted outline style for secondary actions (refresh, safe mode, etc.).
    this.outlined = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color accent;
  final bool expanded;
  final bool outlined;

  @override
  State<NeonButton> createState() => _NeonButtonState();
}

class _NeonButtonState extends State<NeonButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 120),
    lowerBound: 0,
    upperBound: 1,
  );

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final child = GestureDetector(
      onTapDown: (_) => enabled ? _press.forward() : null,
      onTapUp: (_) => enabled ? _press.reverse() : null,
      onTapCancel: () => enabled ? _press.reverse() : null,
      onTap: widget.onPressed,
      child: AnimatedBuilder(
        animation: _press,
        builder: (context, _) {
          final scale = 1 - (_press.value * 0.02);
          final outlined = widget.outlined;
          final fillColor = !enabled
              ? TrustchainColors.surfaceElevated
              : outlined
                  ? Colors.transparent
                  : widget.accent;
          final borderColor = !enabled
              ? TrustchainColors.borderSubtle
              : outlined
                  ? Colors.white.withValues(alpha: 0.35)
                  : widget.accent;
          final fgColor = !enabled
              ? TrustchainColors.textMuted
              : outlined
                  ? TrustchainColors.textPrimary
                  : Colors.white;

          return Transform.scale(
            scale: scale,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                color: fillColor,
                border: Border.all(color: borderColor),
                boxShadow: enabled && !outlined
                    ? [
                        BoxShadow(
                          color: widget.accent.withValues(alpha: 0.22),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.icon != null) ...[
                    Icon(
                      widget.icon,
                      color: fgColor,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                  ],
                  Flexible(
                    child: Text(
                      widget.label,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            color: fgColor,
                            letterSpacing: 0.2,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (widget.expanded) {
      return SizedBox(width: double.infinity, child: child);
    }
    return child;
  }
}
