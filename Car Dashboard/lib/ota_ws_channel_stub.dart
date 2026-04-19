import 'package:web_socket_channel/web_socket_channel.dart';

/// Web (no dart:io): connect without custom upgrade headers.
Future<WebSocketChannel> openOtaWebSocket(Uri uri) async =>
    WebSocketChannel.connect(uri);
