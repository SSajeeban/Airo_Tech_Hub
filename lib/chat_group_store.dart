import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'chat_contact_store.dart';

class SavedChatGroup {
  final String id;
  final String name;
  final List<SavedChatContact> members;
  final String? photoBase64;
  final DateTime createdAt;

  const SavedChatGroup({
    required this.id,
    required this.name,
    required this.members,
    required this.createdAt,
    this.photoBase64,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'members': members.map((member) => member.toJson()).toList(),
    'photoBase64': photoBase64,
    'createdAt': createdAt.toIso8601String(),
  };

  factory SavedChatGroup.fromJson(Map<String, dynamic> json) {
    return SavedChatGroup(
      id: json['id'] as String,
      name: json['name'] as String,
      members: (json['members'] as List)
          .map(
            (item) => SavedChatContact.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(),
      photoBase64: json['photoBase64'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}

class ChatGroupStore {
  static String _key(int memberId, int classGroupId) =>
      'member_${memberId}_class_${classGroupId}_chat_groups';

  static Future<List<SavedChatGroup>> load({
    required int memberId,
    required int classGroupId,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    final raw = prefs.getString(_key(memberId, classGroupId));

    if (raw == null) return [];

    final items = jsonDecode(raw) as List;

    return items.map((item) {
      return SavedChatGroup.fromJson(Map<String, dynamic>.from(item as Map));
    }).toList();
  }

  static Future<SavedChatGroup> create({
    required int memberId,
    required int classGroupId,
    required String name,
    required List<SavedChatContact> members,
    String? photoBase64,
  }) async {
    final cleanName = name.trim();

    if (cleanName.isEmpty || cleanName.length > 100) {
      throw ArgumentError('Invalid group name');
    }

    final uniqueMembers = <String, SavedChatContact>{};

    for (final member in members) {
      final phone = ChatContactStore.normalizePhone(member.phone);

      if (phone.length < 7 || phone.length > 15) {
        throw ArgumentError('Invalid member phone number');
      }

      uniqueMembers[phone] = member;
    }

    if (uniqueMembers.isEmpty) {
      throw ArgumentError('Select at least one contact');
    }

    if (photoBase64 != null && photoBase64.length > 1400000) {
      throw ArgumentError('Group photo is too large');
    }

    final groups = await load(memberId: memberId, classGroupId: classGroupId);

    final now = DateTime.now();
    final random = Random.secure().nextInt(1 << 30);

    final group = SavedChatGroup(
      id: 'group:custom:$memberId:${now.microsecondsSinceEpoch}:$random',
      name: cleanName,
      members: List.unmodifiable(uniqueMembers.values),
      photoBase64: photoBase64,
      createdAt: now,
    );

    groups.add(group);

    final prefs = await SharedPreferences.getInstance();

    final saved = await prefs.setString(
      _key(memberId, classGroupId),
      jsonEncode(groups.map((item) => item.toJson()).toList()),
    );

    if (!saved) {
      throw StateError('Could not save group');
    }

    return group;
  }

  static Future<void> updatePhoto({
    required int memberId,
    required int classGroupId,
    required String groupId,
    required String? photoBase64,
  }) async {
    if (photoBase64 != null && photoBase64.length > 1400000) {
      throw ArgumentError('Group photo is too large');
    }

    final groups = await load(memberId: memberId, classGroupId: classGroupId);

    final index = groups.indexWhere((group) => group.id == groupId);

    if (index == -1) {
      throw StateError('Group not found');
    }

    final group = groups[index];

    groups[index] = SavedChatGroup(
      id: group.id,
      name: group.name,
      members: group.members,
      createdAt: group.createdAt,
      photoBase64: photoBase64,
    );

    final prefs = await SharedPreferences.getInstance();

    final saved = await prefs.setString(
      _key(memberId, classGroupId),
      jsonEncode(groups.map((item) => item.toJson()).toList()),
    );

    if (!saved) {
      throw StateError('Could not update group photo');
    }
  }

  static Future<SavedChatGroup> updateGroup({
    required int memberId,
    required int classGroupId,
    required String groupId,
    String? name,
    List<SavedChatContact>? members,
  }) async {
    final groups = await load(memberId: memberId, classGroupId: classGroupId);

    final index = groups.indexWhere((group) => group.id == groupId);

    if (index == -1) {
      throw StateError('Group not found');
    }

    final current = groups[index];
    final cleanName = (name ?? current.name).trim();

    if (cleanName.isEmpty || cleanName.length > 100) {
      throw ArgumentError('Invalid group name');
    }

    final uniqueMembers = <String, SavedChatContact>{};

    for (final member in members ?? current.members) {
      final phone = ChatContactStore.normalizePhone(member.phone);

      if (phone.length < 7 || phone.length > 15) {
        throw ArgumentError('Invalid member phone number');
      }

      uniqueMembers[phone] = member;
    }

    if (uniqueMembers.isEmpty) {
      throw ArgumentError('Keep at least one group member');
    }

    final updated = SavedChatGroup(
      id: current.id,
      name: cleanName,
      members: List.unmodifiable(uniqueMembers.values),
      photoBase64: current.photoBase64,
      createdAt: current.createdAt,
    );

    groups[index] = updated;

    final prefs = await SharedPreferences.getInstance();

    final saved = await prefs.setString(
      _key(memberId, classGroupId),
      jsonEncode(groups.map((item) => item.toJson()).toList()),
    );

    if (!saved) {
      throw StateError('Could not update group');
    }

    return updated;
  }

  static Future<void> leaveGroup({
    required int memberId,
    required int classGroupId,
    required String groupId,
  }) async {
    if (!groupId.startsWith('group:custom:$memberId:')) {
      throw ArgumentError('Only custom groups can be removed');
    }

    final groups = await load(memberId: memberId, classGroupId: classGroupId);

    final index = groups.indexWhere((group) => group.id == groupId);

    if (index == -1) {
      throw StateError('Group not found');
    }

    groups.removeAt(index);

    final prefs = await SharedPreferences.getInstance();

    final saved = await prefs.setString(
      _key(memberId, classGroupId),
      jsonEncode(groups.map((group) => group.toJson()).toList()),
    );

    if (!saved) {
      throw StateError('Could not leave group');
    }
  }
}
