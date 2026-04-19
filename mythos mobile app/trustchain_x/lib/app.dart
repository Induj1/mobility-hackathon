import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'providers/car_door_controller.dart';
import 'providers/companion_controller.dart';
import 'providers/trustchain_controller.dart';
import 'screens/root_shell.dart';
import 'theme/trustchain_theme.dart';

class TrustchainApp extends StatelessWidget {
  const TrustchainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => CompanionController()..bootstrap(),
        ),
        ChangeNotifierProvider(
          create: (_) => TrustchainController()..start(),
        ),
        ChangeNotifierProvider(
          create: (ctx) {
            final doors = CarDoorController(
              onSocketJson: (msg) {
                ctx.read<CompanionController>().onCompanionSocketJson(msg);
                ctx.read<TrustchainController>().onCarSocketJson(msg);
              },
            );
            doors.start();
            return doors;
          },
        ),
      ],
      child: MaterialApp(
        title: 'TRUSTCHAIN X',
        debugShowCheckedModeBanner: false,
        theme: buildTrustchainTheme(),
        home: const RootShell(),
      ),
    );
  }
}
