import 'constants.dart';

const Map<String, String> kNgrokBrowserHeaders = {
  'ngrok-skip-browser-warning': 'true',
};

const Set<String> kValidCarDoors = {
  'normal',
  'front-left',
  'front-right',
  'back-left',
  'back-right',
  'boot',
  'engine',
};

String carImageUrl(String door) => '$kBackendBaseUrl/static/$door.jpeg';
