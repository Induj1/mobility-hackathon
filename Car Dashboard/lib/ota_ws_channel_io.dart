import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Mobile/desktop: await TLS + WS handshake, send ngrok-friendly headers on upgrade.
Future<WebSocketChannel> openOtaWebSocket(Uri uri) async {
  final channel = IOWebSocketChannel.connect(
    uri,
    headers: {
      'ngrok-skip-browser-warning': 'true',
      'User-Agent': 'Mobility/1.0 (Trustchain-compatible)',
    },
  );
  await channel.ready;
  return channel;
}
