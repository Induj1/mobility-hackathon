import 'package:flutter/material.dart';

import '../providers/companion_controller.dart';
import 'nfc_companion_io.dart'
    if (dart.library.html) 'nfc_companion_stub.dart' as impl;

Future<void> runCompanionNfcScan(
  BuildContext context,
  CompanionController companion,
) {
  return impl.runCompanionNfcScan(context, companion);
}
