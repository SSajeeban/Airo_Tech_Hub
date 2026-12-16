import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart';

typedef AiroMessage = ({
  bool user,
  String text,
  DateTime time,
  String? replyText,
  bool? replyUser,
});

class AiroHistory {
  static final changes = ValueNotifier<int>(0);
  static String _key(int member, int group) => 'airo_history_${member}_$group';
  static Future<List<AiroMessage>> load(int member, int group) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(member, group));
    if (raw == null) return [];
    return (jsonDecode(raw) as List)
        .map<AiroMessage>(
          (item) => (
            user: item['user'] as bool,
            text: item['text'] as String,
            time: DateTime.parse(item['time'] as String),
            replyText: item['replyText'] as String?,
            replyUser: item['replyUser'] as bool?,
          ),
        )
        .toList();
  }

  static Future<void> save(
    int member,
    int group,
    List<AiroMessage> messages,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final ok = await prefs.setString(
      _key(member, group),
      jsonEncode(
        messages
            .map(
              (m) => {
                'user': m.user,
                'text': m.text,
                'time': m.time.toIso8601String(),
                'replyText': m.replyText,
                'replyUser': m.replyUser,
              },
            )
            .toList(),
      ),
    );
    if (!ok) throw StateError('Could not save AI history');
    changes.value++;
  }
}
