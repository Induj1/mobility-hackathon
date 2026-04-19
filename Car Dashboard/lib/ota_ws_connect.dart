import 'package:web_socket_channel/web_socket_channel.dart';

import 'ota_ws_channel_stub.dart'
    if (dart.library.io) 'ota_ws_channel_io.dart' as ota_ws_impl;

Future<WebSocketChannel> openOtaWebSocket(Uri uri) =>
    ota_ws_impl.openOtaWebSocket(uri);
