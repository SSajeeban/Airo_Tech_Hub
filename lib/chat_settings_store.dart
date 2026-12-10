import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ChatSettingsChanges extends ChangeNotifier {
  void publish() {
    notifyListeners();
  }
}

class ChatSettingsStore {
  ChatSettingsStore._();

  static final ChatSettingsChanges changes = ChatSettingsChanges();

  static String _key({
    required int memberId,
    required int groupId,
    required String contactId,
    required String setting,
  }) {
    return 'chat_settings_${memberId}_${groupId}_${contactId}_$setting';
  }

  static Future<bool> getFlag({
    required int memberId,
    required int groupId,
    required String contactId,
    required String setting,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    return prefs.getBool(
          _key(
            memberId: memberId,
            groupId: groupId,
            contactId: contactId,
            setting: setting,
          ),
        ) ??
        false;
  }

  static Future<void> setFlag({
    required int memberId,
    required int groupId,
    required String contactId,
    required String setting,
    required bool value,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    final key = _key(
      memberId: memberId,
      groupId: groupId,
      contactId: contactId,
      setting: setting,
    );

    final saved = await prefs.setBool(key, value);

    if (!saved) {
      throw StateError('Could not save chat setting');
    }

    changes.publish();
  }

  static const languages = ['English', 'Tanglish', 'Tamil', 'Sinhala'];

  static Future<String> getLanguage({
    required int memberId,
    required int groupId,
    required String contactId,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    final language = prefs.getString(
      _key(
        memberId: memberId,
        groupId: groupId,
        contactId: contactId,
        setting: 'language',
      ),
    );

    return languages.contains(language) ? language! : 'English';
  }

  static Future<void> setLanguage({
    required int memberId,
    required int groupId,
    required String contactId,
    required String language,
  }) async {
    if (!languages.contains(language)) {
      throw ArgumentError('Unsupported chat language');
    }

    final prefs = await SharedPreferences.getInstance();

    final saved = await prefs.setString(
      _key(
        memberId: memberId,
        groupId: groupId,
        contactId: contactId,
        setting: 'language',
      ),
      language,
    );

    if (!saved) {
      throw StateError('Could not save chat language');
    }
  }
}
