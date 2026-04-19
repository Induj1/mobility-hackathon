// This is a basic Flutter widget test.
//
// To perform an interaction with a widget, use the WidgetTester utility in the
// flutter_test package.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:provider/provider.dart';

import 'package:mobility/main.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    dotenv.testLoad(fileInput: '');
  });

  testWidgets('dashboard renders key vehicle info', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => OtaAppController(ApiService()),
        child: const MaterialApp(home: DashboardScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    expect(find.textContaining('Mobility ECU'), findsOneWidget);
    expect(find.textContaining('Secure OTA · v'), findsOneWidget);
    expect(find.textContaining('Connecting'), findsOneWidget);
    expect(find.text('Weather'), findsWidgets);
  });
}
