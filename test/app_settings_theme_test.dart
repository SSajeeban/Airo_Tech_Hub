import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:invetory_system/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('app startup resets the saved theme to light', () async {
    SharedPreferences.setMockInitialValues({'airotech_theme': 'dark'});
    final preferences = await SharedPreferences.getInstance();
    final settings = AppSettings.instance;
    final previousMode = settings.themeMode;
    addTearDown(() => settings.syncTheme(previousMode));

    settings.syncTheme(ThemeMode.dark);
    await settings.loadTheme();

    expect(settings.themeMode, ThemeMode.light);
    expect(preferences.getString('airotech_theme'), 'light');
  });
}
