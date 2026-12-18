import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AdminAiMessage {
  final String text;
  final bool isUser;
  final bool isError;
  final String? attachmentName;
  final DateTime time;

  AdminAiMessage({
    required this.text,
    required this.isUser,
    this.isError = false,
    this.attachmentName,
    DateTime? time,
  }) : time = time ?? DateTime.now();

  String get preview {
    if (text.trim().isNotEmpty) return text;
    return attachmentName ?? '';
  }

  Map<String, dynamic> toJson() => {
    'text': text,
    'isUser': isUser,
    'isError': isError,
    'attachmentName': attachmentName,
    'time': time.toIso8601String(),
  };

  factory AdminAiMessage.fromJson(Map<String, dynamic> json) {
    return AdminAiMessage(
      text: json['text'] as String,
      isUser: json['isUser'] as bool,
      isError: json['isError'] as bool? ?? false,
      attachmentName: json['attachmentName'] as String?,
      time: DateTime.parse(json['time'] as String),
    );
  }
}

class AdminAiHistory {
  AdminAiHistory._();

  static final changes = ValueNotifier<int>(0);

  static String _key(String adminId) {
    if (adminId.trim().isEmpty) {
      throw ArgumentError('Admin ID is required');
    }
    return 'airo_admin_ai_history_v1_${Uri.encodeComponent(adminId)}';
  }

  static Future<List<AdminAiMessage>> load(String adminId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(adminId));

    if (raw == null) return [];

    final decoded = jsonDecode(raw) as List;

    return decoded
        .map(
          (item) =>
              AdminAiMessage.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
  }

  static Future<void> save(
    String adminId,
    List<AdminAiMessage> messages,
  ) async {
    final key = _key(adminId);
    final encoded = jsonEncode(
      messages.map((message) => message.toJson()).toList(),
    );

    final prefs = await SharedPreferences.getInstance();
    final saved = await prefs.setString(key, encoded);

    if (!saved) {
      throw StateError('Could not save Admin AI history');
    }

    changes.value++;
  }
}
