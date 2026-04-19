import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:trustchain_x/providers/car_door_controller.dart';
import 'package:trustchain_x/providers/trustchain_controller.dart';
import 'package:trustchain_x/screens/root_shell.dart';
import 'package:trustchain_x/theme/trustchain_theme.dart';

void main() {
  testWidgets('renders TRUSTCHAIN shell', (WidgetTester tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => TrustchainController()..start()),
          ChangeNotifierProvider(
            create: (c) => CarDoorController(
              autoConnect: false,
              onSocketJson: c.read<TrustchainController>().onCarSocketJson,
            )..start(),
          ),
        ],
        child: MaterialApp(
          theme: buildTrustchainTheme(),
          home: const RootShell(),
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining('Trustchain'), findsWidgets);
  });
}
