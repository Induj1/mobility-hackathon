import 'package:flutter/material.dart';
import 'package:nfc_manager/nfc_manager.dart';

import '../core/theme_tokens.dart';
import '../providers/companion_controller.dart';

Future<void> runCompanionNfcScan(
  BuildContext context,
  CompanionController companion,
) async {
  if (!context.mounted) return;
  final available = await NfcManager.instance.isAvailable();
  if (!available) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('NFC is not available on this device.')),
    );
    return;
  }

  try {
    await NfcManager.instance.startSession(
      alertMessage: 'Hold your phone near the vehicle tag',
      onDiscovered: (NfcTag tag) async {
        await NfcManager.instance.stopSession();
        try {
          await companion.postNfcScan();
          if (context.mounted) {
            final msg = companion.toastMessage ?? 'NFC scan completed.';
            companion.clearToast();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  msg,
                  style: const TextStyle(color: TrustchainColors.textPrimary),
                ),
                backgroundColor: TrustchainColors.surfaceElevated,
              ),
            );
          }
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('$e')),
            );
          }
        }
      },
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not start NFC: $e')),
      );
    }
  }
}
