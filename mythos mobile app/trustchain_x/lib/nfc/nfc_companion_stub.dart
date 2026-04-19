import 'package:flutter/material.dart';

import '../core/theme_tokens.dart';
import '../providers/companion_controller.dart';

Future<void> runCompanionNfcScan(
  BuildContext context,
  CompanionController companion,
) async {
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: TrustchainColors.surfaceElevated,
      title: const Text('NFC not available'),
      content: const Text(
        'NFC works on a physical phone. Use “SIMULATE NFC SCAN” to call POST /nfc/scan from the browser or emulator.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}
