import 'package:flutter/material.dart';

import '../core/theme_tokens.dart';
import '../models/vehicle_status.dart';

class TrustBreakdown {
  const TrustBreakdown({
    required this.signatureOk,
    required this.integrityOk,
    required this.versionOk,
  });

  final bool signatureOk;
  final bool integrityOk;
  final bool versionOk;
}

TrustBreakdown trustBreakdownFor(VehicleSecurityStatus status, int score) {
  switch (status) {
    case VehicleSecurityStatus.secure:
      return const TrustBreakdown(
        signatureOk: true,
        integrityOk: true,
        versionOk: true,
      );
    case VehicleSecurityStatus.verifying:
      return TrustBreakdown(
        signatureOk: true,
        integrityOk: score >= 50,
        versionOk: false,
      );
    case VehicleSecurityStatus.threat:
      return TrustBreakdown(
        signatureOk: score >= 70,
        integrityOk: false,
        versionOk: true,
      );
    case VehicleSecurityStatus.unknown:
      return TrustBreakdown(
        signatureOk: score >= 70,
        integrityOk: score >= 55,
        versionOk: score >= 40,
      );
  }
}

class TrustBreakdownList extends StatelessWidget {
  const TrustBreakdownList({super.key, required this.breakdown});

  final TrustBreakdown breakdown;

  @override
  Widget build(BuildContext context) {
    final items = [
      ('Signature', breakdown.signatureOk),
      ('Integrity', breakdown.integrityOk),
      ('Version', breakdown.versionOk),
    ];
    return Column(
      children: [
        for (final item in items) ...[
          Row(
            children: [
              Icon(
                item.$2 ? Icons.verified_rounded : Icons.close_rounded,
                color: item.$2 ? TrustchainColors.success : TrustchainColors.danger,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item.$1,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: TrustchainColors.textMuted,
                      ),
                ),
              ),
              Text(
                item.$2 ? 'OK' : 'Review',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: item.$2
                          ? TrustchainColors.success
                          : TrustchainColors.danger,
                      letterSpacing: 0.2,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}
