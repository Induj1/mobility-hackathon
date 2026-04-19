import 'package:web_socket_channel/web_socket_channel.dart';

import 'car_socket_open_stub.dart'
    if (dart.library.io) 'car_socket_open_io.dart'
    if (dart.library.html) 'car_socket_open_html.dart' as impl;

WebSocketChannel openCarWebSocket(Uri uri) => impl.openCarWebSocket(uri);
