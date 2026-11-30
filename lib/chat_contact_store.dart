import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class SavedChatContact {
  final String name;
  final String phone;

  const SavedChatContact({required this.name, required this.phone});

  Map<String, dynamic> toJson() => {'name': name, 'phone': phone};

  factory SavedChatContact.fromJson(Map<String, dynamic> json) {
    return SavedChatContact(
      name: json['name'] as String,
      phone: json['phone'] as String,
    );
  }
}

class ChatContactStore {
  static String _key(int memberId) => 'member_${memberId}_chat_contacts';

  static String normalizePhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');

    if (digits.length == 10 && digits.startsWith('0')) {
      return '94${digits.substring(1)}';
    }

    if (digits.startsWith('00')) {
      return digits.substring(2);
    }

    return digits;
  }

  static Future<List<SavedChatContact>> load(int memberId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(memberId));

    if (raw == null) return [];

    final items = jsonDecode(raw) as List;

    return items.map((item) {
      return SavedChatContact.fromJson(Map<String, dynamic>.from(item as Map));
    }).toList();
  }

  static Future<bool> add({
    required int memberId,
    required String name,
    required String phone,
  }) async {
    final cleanName = name.trim();
    final cleanPhone = normalizePhone(phone);

    if (cleanName.isEmpty || cleanPhone.length < 7 || cleanPhone.length > 15) {
      throw ArgumentError('Invalid name or phone number');
    }

    final contacts = await load(memberId);

    if (contacts.any((contact) => contact.phone == cleanPhone)) {
      return false;
    }

    contacts.add(SavedChatContact(name: cleanName, phone: cleanPhone));

    final prefs = await SharedPreferences.getInstance();

    final saved = await prefs.setString(
      _key(memberId),
      jsonEncode(contacts.map((contact) => contact.toJson()).toList()),
    );

    if (!saved) {
      throw StateError('Could not save contact');
    }

    return true;
  }
}
