import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:invetory_system/admin/core/providers/app_providers.dart';
import 'package:invetory_system/admin/core/services/storage_service.dart';
import 'package:invetory_system/admin/features/auth/screens/login_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('login page opens light while the app theme is dark', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'airotech_theme': 'dark'});
    final storage = await StorageService.init();
    Brightness? parentBrightness;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
        child: MaterialApp(
          theme: ThemeData.light(),
          darkTheme: ThemeData.dark(),
          themeMode: ThemeMode.dark,
          home: Builder(
            builder: (context) {
              parentBrightness = Theme.of(context).brightness;
              return const LoginScreen();
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(parentBrightness, Brightness.dark);
    final loginContext = tester.element(find.byType(Scaffold));
    expect(Theme.of(loginContext).brightness, Brightness.light);
    expect(
      Theme.of(loginContext).scaffoldBackgroundColor,
      const Color(0xFFF8FAFC),
    );
    expect(find.byTooltip('Dark mode'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Dark mode'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(Scaffold))).brightness,
      Brightness.dark,
    );
    expect(find.byTooltip('Light mode'), findsOneWidget);
  });
}
