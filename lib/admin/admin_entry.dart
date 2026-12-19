import '../services/auth_service.dart' as auth;

// ignore: deprecated_member_use
import 'package:flutter/material.dart' as flutter_material;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/providers/app_providers.dart';
import 'core/routes/app_router.dart';
import 'core/services/storage_service.dart';
import 'core/theme/app_theme.dart';
import 'models/user_session.dart';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/demo_phone_auth_service.dart';

void main() {
  runApp(const AdminEntry());
}

class AdminEntry extends StatefulWidget {
  const AdminEntry({super.key});

  @override
  State<AdminEntry> createState() => _AdminEntryState();
}

class _AdminEntryState extends State<AdminEntry> {
  late final Future<StorageService> _init = _prepare();

  Future<StorageService> _prepare() async {
    final storage = await StorageService.init();
    final user = FirebaseAuth.instance.currentUser;
    var isAdmin = false;
    if (user != null && (user.emailVerified || (user.phoneNumber ?? "").isNotEmpty)) {
      try {
        isAdmin =
            await auth.AuthService.instance.roleFor(user.email ?? "") ==
            auth.UserRole.admin;
      } catch (_) {
        // Role could not be checked, so no admin session.
      }
    }
    final demoPrefs = await SharedPreferences.getInstance();
    final demoPhone = demoPrefs.getString('signed_in_admin_phone');
    final demoAdmin =
        user == null &&
        DemoPhoneAuthService.enabled &&
        demoPhone != null &&
        DemoPhoneAuthService.roleFor(demoPhone) == DemoPhoneRole.admin;
    if (!isAdmin && !demoAdmin) await storage.clearSession();
    if (user != null && isAdmin) {
      final email = (user.email ?? "").isNotEmpty ? user.email! : (user.phoneNumber ?? "");
      await storage.saveSession(
        UserSession(
          token: "firebase_session",
          user: UserProfile(
            id: user.uid,
            email: email,
            displayName: email.contains("@") ? email.split("@").first : email,
            role: UserRole.subscriber,
          ),
        ),
      );
    }
    if (demoAdmin) {
      await storage.saveSession(
        const UserSession(
          token: 'demo_phone_session',
          user: UserProfile(
            id: 'demo_admin',
            email: 'demo-admin@example.invalid',
            displayName: 'Demo Admin',
            role: UserRole.subscriber,
          ),
        ),
      );
    }
    return storage;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<StorageService>(
      future: _init,
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Material(
            child: Center(child: CircularProgressIndicator()),
          );
        }

        return ProviderScope(
          overrides: [storageServiceProvider.overrideWithValue(snap.data!)],
          child: const _AdminApp(),
        );
      },
    );
  }
}

class _AdminApp extends ConsumerWidget {
  const _AdminApp();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    final isTamil = ref.watch(languageProvider) == 'ta';
    final isSinhala = ref.watch(languageProvider) == 'si';

    return MaterialApp.router(
      title: 'AIRO TECHHUB Admin',
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const [
        flutter_material.DefaultMaterialLocalizations.delegate,
      ],
      themeMode: themeMode,
      themeAnimationDuration: const Duration(milliseconds: 500),
      themeAnimationCurve: Curves.easeInOut,
      theme: AppTheme.lightTheme(isTamil: isTamil, isSinhala: isSinhala),
      darkTheme: AppTheme.darkTheme(isTamil: isTamil, isSinhala: isSinhala),
      routerConfig: router,
    );
  }
}
