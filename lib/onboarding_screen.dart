import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'admin/admin_entry.dart' show AdminEntry;
import 'app_settings.dart';

/// Shown only the first time the app is opened (and nobody is signed in).
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  Future<void> _start(BuildContext context) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('onboarding_seen', true);
    } catch (_) {}
    if (!context.mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const AdminEntry()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) {
        final colors = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Scaffold(
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                  child: Column(
                    children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: AppSettings.instance.toggleLanguage,
                          child: Text(AppSettings.instance.languageLabel),
                        ),
                      ),
                      Expanded(
                        child: Center(
                          child: ClipRRect(
                            borderRadius:
                                BorderRadius.circular(isDark ? 24 : 0),
                            child: Image.asset(
                              'assets/images/onboarding.jpg',
                              fit: BoxFit.contain,
                              cacheWidth: 900,
                              color: isDark
                                  ? null
                                  : Theme.of(context).scaffoldBackgroundColor,
                              colorBlendMode: BlendMode.multiply,
                              errorBuilder: (_, _, _) => Icon(
                                Icons.school_outlined,
                                size: 96,
                                color: colors.primary,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Icon(Icons.school_outlined,
                          size: 36, color: colors.primary),
                      const SizedBox(height: 12),
                      Text(
                        tr("Let's Learn Something New"),
                        textAlign: TextAlign.center,
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () => _start(context),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                          child: Text(tr('Get Started')),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
