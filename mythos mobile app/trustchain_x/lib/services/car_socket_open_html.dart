import 'package:web_socket_channel/web_socket_channel.dart';

/// Browser WebSocket handshakes cannot set arbitrary headers; ngrok may still
/// accept the connection. VM builds use [car_socket_open_io.dart] with headers.
WebSocketChannel openCarWebSocket(Uri uri) {
  return WebSocketChannel.connect(uri);
}
