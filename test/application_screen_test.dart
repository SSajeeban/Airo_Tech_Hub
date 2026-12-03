import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:invetory_system/application_screen.dart';
import 'package:invetory_system/home_shell.dart';
import 'package:invetory_system/mock_data.dart';

void main() {
  testWidgets('member enters the home page without an application picker', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 690);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(home: ApplicationScreen(member: MockDb.members.first)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(HomeShell), findsOneWidget);
    expect(find.text('Choose an application'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
