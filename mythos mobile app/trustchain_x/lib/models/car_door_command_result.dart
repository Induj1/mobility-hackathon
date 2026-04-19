/// Response from `POST /demo/car-door/{door}`.
class CarDoorCommandResult {
  const CarDoorCommandResult({
    required this.door,
    required this.clients,
  });

  final String door;
  final int clients;

  factory CarDoorCommandResult.fromJson(Map<String, dynamic> json) {
    final err = json['error'];
    if (err != null) {
      throw FormatException(err is String ? err : err.toString());
    }
    final door = json['door'] as String?;
    if (door == null || door.isEmpty) {
      throw const FormatException('missing door in response');
    }
    final clients = (json['clients'] as num?)?.toInt() ?? 0;
    return CarDoorCommandResult(door: door, clients: clients);
  }
}
