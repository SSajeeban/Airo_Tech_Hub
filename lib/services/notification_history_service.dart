import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_notification.dart';

class NotificationHistory {
  final List<AppNotification> notifications;
  final Set<String> deletedIds;

  NotificationHistory({
    required Iterable<AppNotification> notifications,
    required Iterable<String> deletedIds,
  }) : notifications = List.unmodifiable(notifications),
       deletedIds = Set.unmodifiable(deletedIds);
}

class NotificationHistoryService {
  NotificationHistoryService({required this.recipientId}) {
    if (recipientId.trim().isEmpty) {
      throw ArgumentError('Recipient ID cannot be empty.');
    }
  }

  final String recipientId;

  String get _storageKey =>
      'airo_notification_history_v1_${Uri.encodeComponent(recipientId)}';

  Future<void> _pendingWrite = Future<void>.value();

  Future<NotificationHistory> load() async {
    await _pendingWrite;

    final preferences = await SharedPreferences.getInstance();

    final raw = preferences.getString(_storageKey);

    if (raw == null || raw.isEmpty) {
      return NotificationHistory(notifications: [], deletedIds: {});
    }

    final data = jsonDecode(raw) as Map<String, dynamic>;

    final deletedIds = (data['deletedIds'] as List<dynamic>? ?? [])
        .whereType<String>()
        .toSet();

    final notifications = <String, AppNotification>{};

    for (final entry in data['notifications'] as List<dynamic>? ?? []) {
      final item = AppNotification.fromJson(
        Map<String, dynamic>.from(entry as Map),
      );

      if (item.recipientId != recipientId || deletedIds.contains(item.id)) {
        continue;
      }

      notifications[item.id] = item;
    }

    return NotificationHistory(
      notifications: notifications.values,
      deletedIds: deletedIds,
    );
  }

  Future<void> save({
    required Iterable<AppNotification> notifications,
    required Iterable<String> deletedIds,
  }) {
    final deleted = deletedIds.toSet();

    final items = <String, AppNotification>{};

    for (final item in notifications) {
      if (item.recipientId != recipientId || deleted.contains(item.id)) {
        continue;
      }

      items[item.id] = item;
    }

    final payload = jsonEncode({
      'notifications': items.values.map((item) => item.toJson()).toList(),
      'deletedIds': deleted.toList(),
    });

    final operation = _pendingWrite.then((_) async {
      final preferences = await SharedPreferences.getInstance();

      final saved = await preferences.setString(_storageKey, payload);

      if (!saved) {
        throw StateError('Notification history save failed.');
      }
    });

    _pendingWrite = operation.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {},
    );

    return operation;
  }
}
