import '../../../services/admin_registration_store.dart';
import '../../../services/demo_phone_auth_service.dart';
import '../../../app_settings.dart';

import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/api_client.dart';
import '../services/storage_service.dart';
import '../../models/site_content.dart';
import '../../models/user_session.dart';
import '../../models/app_models.dart';
import '../../models/group_learning_models.dart';
import '../localization/admin_localizations.dart';

// Storage Provider
final storageServiceProvider = Provider<StorageService>((ref) {
  throw UnimplementedError('StorageService must be overridden in main()');
});

// ApiClient Provider
final apiClientProvider = Provider<ApiClient>((ref) {
  final storage = ref.watch(storageServiceProvider);
  return ApiClient(storage);
});

// Site Content Provider (Fetches from https://airotechhub.lk/site)
final siteContentProvider = FutureProvider<SiteContent>((ref) async {
  final client = ref.watch(apiClientProvider);
  return client.fetchSiteContent();
});

// Language Provider ('en', 'ta', or 'si')
class LanguageNotifier extends StateNotifier<String> {
  final StorageService _storage;
  LanguageNotifier(this._storage)
    : super(normalizeAdminLanguage(_storage.getLanguage())) {
    if (state != _storage.getLanguage()) {
      _storage.setLanguage(state);
    }
  }

  void setLanguage(String lang) {
    final normalized = normalizeAdminLanguage(lang);
    _storage.setLanguage(normalized);
    state = normalized;
  }

  void toggleLanguage() {
    final current = normalizeAdminLanguage(state);
    final next = current == 'en'
        ? 'ta'
        : current == 'ta'
        ? 'si'
        : 'en';
    setLanguage(next);
  }
}

final languageProvider = StateNotifierProvider<LanguageNotifier, String>((ref) {
  final storage = ref.watch(storageServiceProvider);
  return LanguageNotifier(storage);
});

// Theme Mode Provider
class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  final StorageService _storage;
  ThemeModeNotifier(this._storage) : super(_loadTheme(_storage));

  static ThemeMode _loadTheme(StorageService storage) {
    final mode = storage.getThemeMode();
    if (mode == 'light') return ThemeMode.light;
    if (mode == 'dark') return ThemeMode.dark;
    return ThemeMode.system;
  }

  void setTheme(ThemeMode mode) {
    state = mode;
    if (mode != ThemeMode.system) AppSettings.instance.syncTheme(mode);
    final str = mode == ThemeMode.light
        ? 'light'
        : mode == ThemeMode.dark
        ? 'dark'
        : 'system';
    _storage.setThemeMode(str);
  }

  void toggleTheme() {
    if (state == ThemeMode.dark) {
      setTheme(ThemeMode.light);
    } else {
      setTheme(ThemeMode.dark);
    }
  }
}

final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>((
  ref,
) {
  final storage = ref.watch(storageServiceProvider);
  return ThemeModeNotifier(storage);
});

// User Session State Notifier
class SessionNotifier extends StateNotifier<UserSession?> {
  final StorageService _storage;
  final ApiClient _client;

  SessionNotifier(this._storage, this._client) : super(_storage.getSession());

  Future<void> register(String name, String email, String password) async {
    throw Exception("Account creation is not available yet");
  }

  Future<bool> updateProfile({
    required String displayName,
    required String email,
  }) async {
    final current = state;
    if (current == null) return false;
    if (current.token == 'demo_phone_session') return false;

    final updated = UserSession(
      token: current.token,
      user: UserProfile(
        id: current.user.id,
        email: email,
        displayName: displayName,
        role: current.user.role,
      ),
    );

    try {
      final saved = await _client.updateProfile(
        displayName: displayName,
        email: email,
      );
      await _storage.saveSession(saved);
      state = saved;
      return true;
    } catch (_) {
      await _storage.saveSession(updated);
      state = updated;
      return false;
    }
  }

  void startApprovedAdminSession(String phone, String otp) {
    final registration = AdminRegistrationStore.instance.findApprovedByPhone(
      phone,
    );

    if (!DemoPhoneAuthService.enabled ||
        otp.trim() != DemoPhoneAuthService.demoOtp ||
        registration == null ||
        FirebaseAuth.instance.currentUser != null) {
      throw StateError('Approved admin access denied');
    }

    state = UserSession(
      token: 'demo_phone_session',
      user: UserProfile(
        id: registration.id,
        email: registration.email,
        displayName: registration.fullName,
        role: UserRole.subscriber,
      ),
    );
  }

  void startDemoAdminSession(String phone, String otp) {
    if (!DemoPhoneAuthService.verifyOtp(phone, otp) ||
        DemoPhoneAuthService.roleFor(phone) != DemoPhoneRole.admin ||
        FirebaseAuth.instance.currentUser != null) {
      throw StateError('Demo admin access denied');
    }

    state = const UserSession(
      token: 'demo_phone_session',
      user: UserProfile(
        id: 'demo_admin',
        email: 'demo-admin@example.invalid',
        displayName: 'Demo Admin',
        role: UserRole.subscriber,
      ),
    );
  }

  Future<void> startAdminSession() async {
    final user = FirebaseAuth.instance.currentUser!;
    final email = user.email ?? '';
    final profile = UserProfile(
      id: user.uid,
      email: email,
      displayName: email.split('@').first,
      role: UserRole.subscriber,
    );
    final session = UserSession(token: 'firebase_session', user: profile);
    await _storage.saveSession(session);
    state = session;
  }

  Future<void> logout() async {
    if (DemoPhoneAuthService.enabled && state?.token == 'demo_phone_session') {
      state = null;
      return;
    }

    await FirebaseAuth.instance.signOut();
    await _storage.clearSession();
    state = null;
  }
}

final sessionProvider = StateNotifierProvider<SessionNotifier, UserSession?>((
  ref,
) {
  final storage = ref.watch(storageServiceProvider);
  final client = ref.watch(apiClientProvider);
  return SessionNotifier(storage, client);
});

// Mock / Initial Data Providers for Workspace
final groupsProvider = StateProvider<List<GroupModel>>((ref) {
  return [
    GroupModel(
      id: 'grp_01',
      name: 'Advanced Mathematics Cohort 2026',
      code: 'MATH26',
      description: 'Calculus, Vectors, and Complex Numbers weekly masterclass',
      memberCount: 42,
      schedule: 'Tues & Thurs 5:30 PM',
      createdAt: DateTime.now().subtract(const Duration(days: 30)),
    ),
    GroupModel(
      id: 'grp_02',
      name: 'A/L Combined Mathematics Batch',
      code: 'ALCM01',
      description: 'Theory revisions and past paper discussions',
      memberCount: 68,
      schedule: 'Sat & Sun 8:00 AM',
      createdAt: DateTime.now().subtract(const Duration(days: 60)),
    ),
    GroupModel(
      id: 'grp_03',
      name: 'Python & AI Fundamentals',
      code: 'PYAI03',
      description: 'Hands-on programming, machine learning, and AI prompting',
      memberCount: 35,
      schedule: 'Wednesdays 6:00 PM',
      createdAt: DateTime.now().subtract(const Duration(days: 15)),
    ),
  ];
});

final membersProvider = StateProvider<List<MemberModel>>((ref) {
  return [
    const MemberModel(
      id: 'm_01',
      name: 'Kavindu Perera',
      initial: 'K.',
      email: 'kavindu@gmail.com',
      phone: '+94 77 123 4567',
      groupName: 'Advanced Mathematics Cohort 2026',
      status: 'Active',
      groupId: 'grp_01',
    ),
    const MemberModel(
      id: 'm_02',
      name: 'Tharushi Silva',
      initial: 'T.',
      email: 'tharushi@yahoo.com',
      phone: '+94 71 987 6543',
      groupName: 'Advanced Mathematics Cohort 2026',
      status: 'Active',
      groupId: 'grp_01',
    ),
    const MemberModel(
      id: 'm_03',
      name: 'Senthil Kumar',
      initial: 'S.',
      email: 'senthil@outlook.com',
      phone: '+94 75 456 7890',
      groupName: 'A/L Combined Mathematics Batch',
      status: 'Active',
      groupId: 'grp_02',
    ),
    const MemberModel(
      id: 'm_04',
      name: 'Nadeeka Wickramasinghe',
      initial: 'N.',
      email: 'nadeeka@gmail.com',
      phone: '+94 70 334 5566',
      groupName: 'Python & AI Fundamentals',
      status: 'Active',
      groupId: 'grp_03',
    ),
  ];
});

final noticesProvider = StateProvider<List<NoticeModel>>((ref) {
  return [
    NoticeModel(
      id: 'not_01',
      title: 'Monthly Mock Exam Scheduled for Saturday',
      titleTa: 'மாதாந்திர மாதிரித் தேர்வு சனிக்கிழமை நடைபெறும்',
      titleSi: 'මාසික ආදර්ශ විභාගය සෙනසුරාදා පැවැත්වේ',
      content: 'All registered students must join the exam room 15 minutes prior to the start time with your study materials ready.',
      contentTa: 'பதிவு செய்த அனைத்து மாணவர்களும் தங்கள் கற்றல் பொருட்களுடன் தொடக்க நேரத்திற்கு 15 நிமிடங்களுக்கு முன்பே தேர்வு அறையில் இணைய வேண்டும்.',
      contentSi: 'ලියාපදිංචි වූ සියලුම සිසුන් තම අධ්‍යයන ද්‍රව්‍ය සූදානම් කරගෙන ආරම්භක වේලාවට මිනිත්තු 15කට පෙර විභාග කාමරයට එක්වන්න.',
      isPinned: true,
      publishedAt: DateTime.now().subtract(const Duration(hours: 4)),
      author: 'Academic Coordinator',
    ),
    NoticeModel(
      id: 'not_02',
      title: 'New AI Teacher Learning Modules Released',
      titleTa: 'புதிய AI ஆசிரியர் கற்றல் தொகுதிகள் வெளியிடப்பட்டுள்ளன',
      titleSi: 'නව AI ගුරු ඉගෙනුම් පාඩම් නිකුත් කර ඇත',
      content: 'Students can now generate practice quizzes and study notes directly within their library tab.',
      contentTa: 'மாணவர்கள் இப்போது தங்கள் நூலகத் தாவலில் நேரடியாக பயிற்சி வினாடி வினாக்கள் மற்றும் குறிப்புகளை உருவாக்க முடியும்.',
      contentSi: 'සිසුන්ට දැන් තම පුස්තකාල පටිත්ත තුළම පුහුණු ප්‍රශ්නාවලි සහ අධ්‍යයන සටහන් සකස් කළ හැකිය.',
      isPinned: false,
      publishedAt: DateTime.now().subtract(const Duration(days: 2)),
      author: 'AIRO Techhub Support',
    ),
  ];
});

final groupQuizzesProvider = StateProvider<List<GroupQuiz>>((ref) {
  return ref.watch(storageServiceProvider).getGroupQuizzes();
});

final groupScheduledMeetingsProvider =
    StateProvider<List<GroupScheduledMeeting>>((ref) {
      return ref.watch(storageServiceProvider).getGroupMeetings();
    });

final meetingsProvider = StateProvider<List<MeetingModel>>((ref) {
  final now = DateTime.now();
  final groups = ref.watch(groupsProvider);
  final savedMeetings = ref
      .watch(storageServiceProvider)
      .getGroupMeetings()
      .map((meeting) {
        final group = groups
            .where((group) => group.id == meeting.groupId)
            .firstOrNull;
        return MeetingModel(
          id: 'group-scheduled-${meeting.id}',
          title: meeting.title,
          groupName: group?.name ?? 'Group',
          scheduledTime: meeting.scheduledAt,
          durationMinutes: 60,
          meetingUrl: meeting.meetingLink,
          isLive: false,
        );
      });
  return [
    ...savedMeetings,
    MeetingModel(
      id: 'demo-today-meeting',
      title: 'Demo Maths Class',
      groupName: 'All Students',
      scheduledTime: DateTime(now.year, now.month, now.day, 10),
      durationMinutes: 120,
      meetingUrl: 'https://meet.jit.si/airo-demo-today-class',
      isLive: false,
    ),
    MeetingModel(
      id: 'demo-december-12-meeting',
      title: 'Demo Maths Class',
      groupName: 'All Students',
      scheduledTime: DateTime(now.year, 12, 12, 10),
      durationMinutes: 120,
      meetingUrl: 'https://meet.jit.si/airo-demo-december-12-class',
      isLive: false,
    ),
  ];
});

final paymentsProvider = StateProvider<List<PaymentModel>>((ref) {
  return [
    PaymentModel(
      id: 'pay_01',
      memberName: 'Kavindu Perera',
      groupName: 'Advanced Mathematics Cohort 2026',
      amount: 3500.0,
      currency: 'LKR',
      scheduleType: 'Monthly',
      dueDate: DateTime.now().add(const Duration(days: 5)),
      isPaid: true,
      paidAt: DateTime.now().subtract(const Duration(days: 1)),
    ),
    PaymentModel(
      id: 'pay_02',
      memberName: 'Tharushi Silva',
      groupName: 'Advanced Mathematics Cohort 2026',
      amount: 3500.0,
      currency: 'LKR',
      scheduleType: 'Monthly',
      dueDate: DateTime.now().subtract(const Duration(days: 2)),
      isPaid: false,
    ),
    PaymentModel(
      id: 'pay_03',
      memberName: 'Senthil Kumar',
      groupName: 'A/L Combined Mathematics Batch',
      amount: 4000.0,
      currency: 'LKR',
      scheduleType: 'Monthly',
      dueDate: DateTime.now().add(const Duration(days: 10)),
      isPaid: false,
    ),
  ];
});

final libraryItemsProvider = StateProvider<List<LibraryItem>>((ref) {
  return [
    LibraryItem(
      id: 'lib_01',
      title: 'Calculus Volume 1 - Complete Formula Sheet.pdf',
      folder: 'Combined Mathematics',
      fileType: 'PDF',
      size: '3.2 MB',
      uploadedAt: DateTime.now().subtract(const Duration(days: 4)),
    ),
    LibraryItem(
      id: 'lib_02',
      title: 'AI Prompt Engineering Cheat Sheet.pdf',
      folder: 'Python & AI',
      fileType: 'PDF',
      size: '1.8 MB',
      uploadedAt: DateTime.now().subtract(const Duration(days: 8)),
    ),
    LibraryItem(
      id: 'lib_03',
      title: 'Weekly Problem Set 04 - Mechanics.pdf',
      folder: 'Assignments',
      fileType: 'PDF',
      size: '950 KB',
      uploadedAt: DateTime.now().subtract(const Duration(days: 1)),
    ),
  ];
});

final adminNotificationContactProvider = StateProvider.autoDispose<String?>(
  (ref) => null,
);
