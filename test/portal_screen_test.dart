import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:invetory_system/app_settings.dart';
import 'package:invetory_system/portal_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('unified portal login fits narrow screens', (tester) async {
    tester.view.physicalSize = const Size(320, 690);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    AppSettings.instance.setLanguage('English');

    await tester.pumpWidget(
      const MaterialApp(home: PortalScreen(memberPage: Placeholder())),
    );
    await tester.pumpAndSettle();

    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      Colors.white,
    );

    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Sign in to continue to your portal'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);

    final signIn = find.widgetWithText(FilledButton, 'SIGN IN');

    expect(signIn, findsOneWidget);
    expect(
      tester.widget<FilledButton>(signIn).style?.backgroundColor?.resolve({}),
      const Color(0xFF1B9A85),
    );

    expect(find.byType(Image), findsOneWidget);
    expect(find.text('app.airotechhub.lk'), findsNothing);
    expect(find.text('© ${DateTime.now().year} Airo Techhub'), findsOneWidget);

    final footerRect = tester.getRect(
      find.byKey(const ValueKey('portal-footer')),
    );

    expect(tester.view.physicalSize.height - footerRect.bottom, lessThan(30));

    await tester.ensureVisible(signIn);
    await tester.tap(signIn);
    await tester.pump();

    expect(find.text('Enter a valid email'), findsOneWidget);

    final createAccount = find.widgetWithText(TextButton, 'Create account');

    await tester.ensureVisible(createAccount);
    await tester.tap(createAccount);
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNWidgets(3));
    expect(find.text('Confirm password'), findsOneWidget);
    expect(find.text('CREATE ACCOUNT'), findsOneWidget);

    final back = find.widgetWithText(TextButton, 'Back to sign in');

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await tester.ensureVisible(back);
    await tester.pumpAndSettle();

    expect(back.hitTestable(), findsOneWidget);
    await tester.tap(back);
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('Welcome back'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
