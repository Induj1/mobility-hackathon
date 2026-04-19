import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

WebSocketChannel openCarWebSocket(Uri uri) {
  return IOWebSocketChannel.connect(
    uri,
    headers: const {'ngrok-skip-browser-warning': 'true'},
  );
}
