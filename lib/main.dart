// ignore: deprecated_member_use
import 'package:flutter/material.dart' as flutter_material;
import 'package:material_ui/material_ui.dart';
import 'package:firebase_core/firebase_core.dart';

import 'firebase_options.dart';

import 'services/auth_service.dart' as auth;
import 'services/demo_phone_auth_service.dart';
import 'services/member_service.dart';

import 'app_settings.dart';
import 'haptics.dart';
import 'admin/admin_entry.dart' show AdminEntry;
import 'application_screen.dart';
import 'mock_data.dart';
import 'onboarding_screen.dart';
import 'splash_intro.dart';

import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await AppSettings.instance.loadTheme();
  await AppSettings.instance.loadGlass();
  final email = await auth.AuthService.instance
      .memberEmailForCurrentUser()
      .catchError((_) => null);
  Member? member;
  if (email != null) {
    try {
      if (await auth.AuthService.instance.roleFor(email) ==
          auth.UserRole.member) {
        member = await loadMember(email);
      }
    } catch (_) {}
  }
  if (email == null && DemoPhoneAuthService.enabled) {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedPhone = prefs.getString('signed_in_phone');
      if (savedPhone != null) {
        member = DemoPhoneAuthService.findMember(savedPhone);
      }
    } catch (_) {}
  }
  var showOnboarding = false;
  if (email == null) {
    try {
      final prefs = await SharedPreferences.getInstance();
      showOnboarding = !(prefs.getBool('onboarding_seen') ?? false);
    } catch (_) {}
  }
  runApp(AiroApp(startMember: member, showOnboarding: showOnboarding));
}

class AiroApp extends StatelessWidget {
  const AiroApp({super.key, this.startMember, this.showOnboarding = false});

  final Member? startMember;
  final bool showOnboarding;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) => MaterialApp(
        title: 'Airo Techhub',
        builder: (context, child) => Listener(
          onPointerDown: (_) => AppHaptics.tap(),
          child: SafeArea(top: false, child: child ?? const SizedBox.shrink()),
        ),
        debugShowCheckedModeBanner: false,
        localizationsDelegates: const [
          flutter_material.DefaultMaterialLocalizations.delegate,
        ],
        themeMode: AppSettings.instance.themeMode,
        theme: ThemeData(
          fontFamilyFallback: const [
            'Inter',
            'Noto Sans Tamil',
            'Noto Sans Sinhala',
          ],
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1B9A85)),
          scaffoldBackgroundColor: const Color(0xFFF8FAFB),
        ),
        darkTheme: ThemeData(
          fontFamilyFallback: const [
            'Inter',
            'Noto Sans Tamil',
            'Noto Sans Sinhala',
          ],
          brightness: Brightness.dark,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF1B9A85),
            brightness: Brightness.dark,
          ),
        ),
        home: SplashIntro(
          next: startMember != null
              ? ApplicationScreen(member: startMember!)
              : showOnboarding
              ? const OnboardingScreen()
              : const AdminEntry(),
        ),
      ),
    );
  }
}

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final TextEditingController _codeController = TextEditingController();

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  void _joinGroup() {
    final code = _codeController.text.trim();

    final message = code.length == 8
        ? '${tr('Code')}: $code'
        : tr('Class code must be 8 characters');

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    const navy = Color(0xFF1F2A5A);
    const teal = Color(0xFF1B9A85);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 24),

                  const Text(
                    'AIRO',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 40,
                      fontWeight: FontWeight.w800,
                      color: navy,
                    ),
                  ),

                  const Text(
                    'TECHHUB',
                    textAlign: TextAlign.center,
                    style: TextStyle(letterSpacing: 6, color: navy),
                  ),

                  const SizedBox(height: 32),

                  Text(
                    tr('Join your teacher\'s class'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: navy,
                    ),
                  ),

                  const SizedBox(height: 8),

                  Text(
                    tr('Enter the code from your group admin.'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.black54),
                  ),

                  const SizedBox(height: 24),

                  Card(
                    elevation: 2,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _codeController,
                            textCapitalization: TextCapitalization.characters,
                            maxLength: 8,
                            decoration: InputDecoration(
                              labelText: tr('Class code'),
                              hintText: 'ABCD2345',
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),

                          const SizedBox(height: 8),

                          FilledButton(
                            onPressed: _joinGroup,
                            style: FilledButton.styleFrom(
                              backgroundColor: teal,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                            ),
                            child: Text(tr('Join your group')),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  Text(
                    tr('Already in a class?'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.black54),
                  ),

                  const SizedBox(height: 8),

                  OutlinedButton(
                    onPressed: () {},
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: Text(tr('Sign in with your phone')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
