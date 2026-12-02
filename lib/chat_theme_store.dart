import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ChatThemeOption {
  final String id;
  final String name;
  final Color lightBackground;
  final Color darkBackground;
  final Color lightBubble;
  final Color darkBubble;

  const ChatThemeOption({
    required this.id,
    required this.name,
    required this.lightBackground,
    required this.darkBackground,
    required this.lightBubble,
    required this.darkBubble,
  });

  Color background(bool isDark) => isDark ? darkBackground : lightBackground;

  Color bubble(bool isDark) => isDark ? darkBubble : lightBubble;
}

class ChatThemeStore {
  static const themes = <ChatThemeOption>[
    ChatThemeOption(
      id: 'default',
      name: 'Default',
      lightBackground: Color(0xFFF0F3F1),
      darkBackground: Color(0xFF101918),
      lightBubble: Color(0xFFD5F1DF),
      darkBubble: Color(0xFF164C40),
    ),
    ChatThemeOption(
      id: 'ocean',
      name: 'Ocean',
      lightBackground: Color(0xFFE0F2FE),
      darkBackground: Color(0xFF102635),
      lightBubble: Color(0xFFBAE6FD),
      darkBubble: Color(0xFF174B68),
    ),
    ChatThemeOption(
      id: 'rose',
      name: 'Rose',
      lightBackground: Color(0xFFFCE7F3),
      darkBackground: Color(0xFF301D29),
      lightBubble: Color(0xFFF9C6E0),
      darkBubble: Color(0xFF70344F),
    ),
    ChatThemeOption(
      id: 'lavender',
      name: 'Lavender',
      lightBackground: Color(0xFFEDE9FE),
      darkBackground: Color(0xFF241D38),
      lightBubble: Color(0xFFDDD6FE),
      darkBubble: Color(0xFF4C3B78),
    ),
    ChatThemeOption(
      id: 'peach',
      name: 'Peach',
      lightBackground: Color(0xFFFFF1E6),
      darkBackground: Color(0xFF302219),
      lightBubble: Color(0xFFFED7AA),
      darkBubble: Color(0xFF754626),
    ),
    ChatThemeOption(
      id: 'mint',
      name: 'Mint',
      lightBackground: Color(0xFFE0F7F1),
      darkBackground: Color(0xFF132D26),
      lightBubble: Color(0xFFB5EAD7),
      darkBubble: Color(0xFF205C49),
    ),
  ];

  static ChatThemeOption find(String? id) {
    return themes.firstWhere(
      (theme) => theme.id == id,
      orElse: () => themes.first,
    );
  }

  static String _key({
    required int memberId,
    required int groupId,
    required String conversationId,
  }) {
    return 'chat_theme_${memberId}_${groupId}_$conversationId';
  }

  static Future<ChatThemeOption> load({
    required int memberId,
    required int groupId,
    required String conversationId,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    final id = prefs.getString(
      _key(
        memberId: memberId,
        groupId: groupId,
        conversationId: conversationId,
      ),
    );

    return find(id);
  }

  static Future<void> save({
    required int memberId,
    required int groupId,
    required String conversationId,
    required String themeId,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    final saved = await prefs.setString(
      _key(
        memberId: memberId,
        groupId: groupId,
        conversationId: conversationId,
      ),
      find(themeId).id,
    );

    if (!saved) {
      throw StateError('Could not save chat theme');
    }
  }

  static Future<void> reset({
    required int memberId,
    required int groupId,
    required String conversationId,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    final removed = await prefs.remove(
      _key(
        memberId: memberId,
        groupId: groupId,
        conversationId: conversationId,
      ),
    );

    if (!removed) {
      throw StateError('Could not reset chat theme');
    }
  }
}
