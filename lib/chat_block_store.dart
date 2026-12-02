import 'package:shared_preferences/shared_preferences.dart';

class ChatBlockStore {
  ChatBlockStore._();

  static String _key({required int memberId, required String contactId}) {
    return 'member_${memberId}_blocked_$contactId';
  }

  static Future<bool> isBlocked({
    required int memberId,
    required String contactId,
  }) async {
    if (contactId.startsWith('group:')) {
      return false;
    }

    final prefs = await SharedPreferences.getInstance();

    return prefs.getBool(_key(memberId: memberId, contactId: contactId)) ??
        false;
  }

  static Future<void> setBlocked({
    required int memberId,
    required String contactId,
    required bool blocked,
  }) async {
    if (contactId.startsWith('group:')) {
      throw ArgumentError('Group chats cannot be blocked');
    }

    final prefs = await SharedPreferences.getInstance();

    final key = _key(memberId: memberId, contactId: contactId);

    final saved = blocked
        ? await prefs.setBool(key, true)
        : await prefs.remove(key);

    if (!saved) {
      throw StateError('Could not update blocked status');
    }
  }
}
