import '../../models/app_models.dart';

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../models/group_learning_models.dart';
import '../../models/user_session.dart';

class StorageService {
  static const String _keyToken = 'airotech_token';
  static const String _keyUser = 'airotech_user';
  static const String _keyLanguage = 'airotech_language';
  static const String _keyTheme = 'airotech_theme';
  static const String _keyOrganizationName = 'airotech_organization_name';
  static const String _keyOrganizationLogo = 'airotech_organization_logo';
  static const String _keyProfilePhoto = 'airotech_profile_photo';
  static const String _keyChatStatus = 'airotech_chat_status';
  static const String _keyGroupQuizzes = 'airotech_group_quizzes';
  static const String _keyGroupMeetings = 'airotech_group_meetings';
  static const String _keyGroupClasses = 'airotech_group_classes';

  final SharedPreferences _prefs;

  StorageService(this._prefs);

  static Future<StorageService> init() async {
    final prefs = await SharedPreferences.getInstance();
    return StorageService(prefs);
  }

  // Session
  Future<void> saveSession(UserSession session) async {
    await _prefs.setString(_keyToken, session.token);
    await _prefs.setString(_keyUser, jsonEncode(session.user.toJson()));
  }

  UserSession? getSession() {
    final token = _prefs.getString(_keyToken);
    final userJson = _prefs.getString(_keyUser);
    if (token != null && userJson != null) {
      try {
        final map = jsonDecode(userJson) as Map<String, dynamic>;
        return UserSession(token: token, user: UserProfile.fromJson(map));
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  Future<void> clearSession() async {
    await _prefs.remove(_keyToken);
    await _prefs.remove(_keyUser);
  }

  // Language: 'en' or 'ta'
  String getLanguage() => _prefs.getString(_keyLanguage) ?? 'en';
  Future<void> setLanguage(String lang) => _prefs.setString(_keyLanguage, lang);

  // Theme: 'system', 'light', 'dark'
  String getThemeMode() => _prefs.getString(_keyTheme) ?? 'system';
  Future<void> setThemeMode(String theme) => _prefs.setString(_keyTheme, theme);

  bool getAdminGlass() => _prefs.getBool('airotech_admin_glass') ?? false;
  Future<void> setAdminGlass(bool v) => _prefs.setBool('airotech_admin_glass', v);

  String getOrganizationName() => _prefs.getString(_keyOrganizationName) ?? '';
  Future<void> setOrganizationName(String name) =>
      _prefs.setString(_keyOrganizationName, name);

  String getOrganizationLogo() => _prefs.getString(_keyOrganizationLogo) ?? '';
  Future<void> setOrganizationLogo(String base64) =>
      _prefs.setString(_keyOrganizationLogo, base64);

  String getProfilePhoto() => _prefs.getString(_keyProfilePhoto) ?? '';
  Future<void> setProfilePhoto(String base64) =>
      _prefs.setString(_keyProfilePhoto, base64);

  String getChatStatus() => _prefs.getString(_keyChatStatus) ?? 'available';
  Future<void> setChatStatus(String status) =>
      _prefs.setString(_keyChatStatus, status);

  List<GroupQuiz> getGroupQuizzes() =>
      _readModels(_keyGroupQuizzes, GroupQuiz.fromJson);

  Future<void> saveGroupQuizzes(List<GroupQuiz> quizzes) => _saveModels(
    _keyGroupQuizzes,
    quizzes.map((quiz) => quiz.toJson()).toList(),
  );

  List<GroupScheduledMeeting> getGroupMeetings() =>
      _readModels(_keyGroupMeetings, GroupScheduledMeeting.fromJson);

  Future<void> saveGroupMeetings(List<GroupScheduledMeeting> meetings) =>
      _saveModels(
        _keyGroupMeetings,
        meetings.map((meeting) => meeting.toJson()).toList(),
      );

  List<GroupScheduledClass> getGroupClasses() =>
      _readModels(_keyGroupClasses, GroupScheduledClass.fromJson);

  Future<void> saveGroupClasses(List<GroupScheduledClass> classes) =>
      _saveModels(
        _keyGroupClasses,
        classes.map((scheduledClass) => scheduledClass.toJson()).toList(),
      );

  static const String _keyDemoPayments = 'airo_admin_demo_payments_v1';

  List<PaymentModel> getDemoPayments() {
    return _readModels(_keyDemoPayments, (json) {
      final amount = json['amount'];
      final memberId = json['memberId'];
      final id = json['id'];
      final dueDate = json['dueDate'];

      if (amount is! num ||
          !amount.isFinite ||
          amount <= 0 ||
          id is! String ||
          id.isEmpty ||
          memberId is! String ||
          !RegExp(r'^demo_member_[1-4]$').hasMatch(memberId) ||
          json['currency'] != 'LKR' ||
          dueDate is! String ||
          DateTime.tryParse(dueDate) == null ||
          json['isPaid'] is! bool) {
        throw const FormatException('Invalid stored demo payment');
      }

      return PaymentModel.fromJson(json);
    });
  }

  Future<void> saveDemoPayments(List<PaymentModel> payments) async {
    final demoPayments = payments.where((payment) {
      return RegExp(r'^demo_member_[1-4]$').hasMatch(payment.memberId ?? '');
    }).toList();

    for (final payment in demoPayments) {
      if (payment.id.isEmpty ||
          !payment.amount.isFinite ||
          payment.amount <= 0 ||
          payment.currency != 'LKR') {
        throw const FormatException('Invalid demo payment');
      }
    }

    await _saveModels(
      _keyDemoPayments,
      demoPayments.map((p) => p.toJson()).toList(),
    );
  }

  List<T> _readModels<T>(
    String key,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    final stored = _prefs.getString(key);
    if (stored == null) return [];
    final decoded = jsonDecode(stored);
    if (decoded is! List) {
      throw FormatException('Stored data for $key must be a list.');
    }
    return decoded.map((item) {
      if (item is! Map<String, dynamic>) {
        throw FormatException('Stored item for $key must be an object.');
      }
      return fromJson(item);
    }).toList();
  }

  Future<void> _saveModels(
    String key,
    List<Map<String, dynamic>> models,
  ) async {
    final saved = await _prefs.setString(key, jsonEncode(models));
    if (!saved) throw StateError('Could not save data for $key.');
  }
}
