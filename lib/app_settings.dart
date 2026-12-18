import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'translations.dart';

class AppSettings extends ChangeNotifier {
  AppSettings._();

  static final AppSettings instance = AppSettings._();

  String language = 'English';
  ThemeMode themeMode = ThemeMode.light;
  bool glassTheme = false;

  bool get isTamil => language == 'Tamil';
  bool get isSinhala => language == 'Sinhala';

  String get languageLabel {
    switch (language) {
      case 'Tamil':
        return 'த';
      case 'Sinhala':
        return 'සි';
      default:
        return 'EN';
    }
  }

  void setLanguage(String value) {
    if (!['English', 'Tamil', 'Sinhala'].contains(value)) return;

    if (language != value) {
      language = value;
      notifyListeners();
    }
  }

  void toggleLanguage() {
    switch (language) {
      case 'English':
        setLanguage('Tamil');
        break;
      case 'Tamil':
        setLanguage('Sinhala');
        break;
      default:
        setLanguage('English');
    }
  }

  Future<void> loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString('airotech_theme') ?? 'light';
    syncTheme(
      value == 'dark'
          ? ThemeMode.dark
          : value == 'system'
          ? ThemeMode.system
          : ThemeMode.light,
    );
  }

  Future<void> loadGlass() async {
    final prefs = await SharedPreferences.getInstance();
    glassTheme = prefs.getBool('airotech_glass') ?? false;
    notifyListeners();
  }

  void setGlass(bool value) {
    if (glassTheme == value) return;
    glassTheme = value;
    SharedPreferences.getInstance().then((p) => p.setBool('airotech_glass', value));
    notifyListeners();
  }

  void syncTheme(ThemeMode mode) {
    if (themeMode == mode) return;
    themeMode = mode;
    notifyListeners();
  }

  void toggleTheme() {
    themeMode = themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    final value = themeMode == ThemeMode.dark ? 'dark' : 'light';
    SharedPreferences.getInstance().then(
      (p) => p.setString('airotech_theme', value),
    );
    notifyListeners();
  }

  String tr(String english) {
    switch (language) {
      case 'Tamil':
        return tamilTexts[english] ?? english;
      case 'Sinhala':
        return sinhalaTexts[english] ?? english;
      default:
        return english;
    }
  }
}

String tr(String english) => AppSettings.instance.tr(english);
