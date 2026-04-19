/// Wired from [OtaWsBootstrap] so NFC code stays out of `main.dart` import cycles.
void Function(String vehicleId)? onNfcVehicleScanned;

void registerNfcVehicleHandler(void Function(String vehicleId)? handler) {
  onNfcVehicleScanned = handler;
}

void dispatchNfcVehicleScanned(String vehicleId) {
  onNfcVehicleScanned?.call(vehicleId);
}
