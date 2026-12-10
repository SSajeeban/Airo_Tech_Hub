import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/app_notification.dart';
import 'notification_history_service.dart';

class AppNotificationStore extends ChangeNotifier {
  AppNotificationStore({required this.recipientId})
    : _history = NotificationHistoryService(recipientId: recipientId);

  final String recipientId;
  final NotificationHistoryService _history;

  final Map<String, AppNotification> _items = {};
  final Set<String> _deletedIds = {};

  bool _loading = false;
  bool _disposed = false;
  bool _initialized = false;

  String? _error;
  Future<void>? _initialization;

  bool get isLoading => _loading;

  bool get isInitialized => _initialized;

  String? get error => _error;

  List<AppNotification> get notifications {
    final items = _items.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return List.unmodifiable(items);
  }

  int get unreadCount => _items.values.where((item) => item.isUnread).length;

  List<AppNotification> filtered(NotificationCategory? category) {
    if (category == null) return notifications;

    return List.unmodifiable(
      notifications.where((item) => item.category == category),
    );
  }

  int unreadCountFor(NotificationCategory category) {
    return _items.values
        .where((item) => item.category == category && item.isUnread)
        .length;
  }

  Future<void> initialize() {
    if (_disposed || _initialized) {
      return Future<void>.value();
    }

    return _initialization ??= _restoreHistory();
  }

  Future<void> _restoreHistory() async {
    setLoading(true);

    try {
      final history = await _history.load();

      if (_disposed) return;

      _deletedIds.addAll(history.deletedIds);

      _items.removeWhere((id, item) => _deletedIds.contains(id));

      for (final savedItem in history.notifications) {
        final item = _maskedChatNotification(savedItem);
        if (item.recipientId != recipientId || _deletedIds.contains(item.id)) {
          continue;
        }

        final existing = _items[item.id];

        if (existing == null) {
          _items[item.id] = item;
        } else if (existing.isUnread && item.isRead) {
          _items[item.id] = existing.markAsRead(item.readAt!);
        }
      }

      _initialized = true;
      _error = null;

      unawaited(_persist());
    } catch (error) {
      if (!_disposed) {
        _error = 'Unable to load notification history.';
        debugPrint('Notification history load: $error');
      }
    } finally {
      _initialization = null;

      if (!_disposed) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> _persist() async {
    if (_disposed || !_initialized) return;

    try {
      final safeHistory = notifications.map((item) {
        if (item.category != NotificationCategory.chat) {
          return item;
        }

        return AppNotification(
          id: item.id,
          recipientId: item.recipientId,
          sourceId: item.sourceId,
          category: item.category,
          event: item.event,
          priority: item.priority,
          title: 'Chat',
          message: 'New message',
          targetId: item.targetId,
          createdAt: item.createdAt,
          readAt: item.readAt,
        );
      }).toList();

      await _history.save(notifications: safeHistory, deletedIds: _deletedIds);
    } catch (error) {
      if (!_disposed) {
        setError('Unable to save notification history.');
        debugPrint('Notification history save: $error');
      }
    }
  }

  void _publishChanges() {
    if (_disposed) return;

    unawaited(_persist());
    notifyListeners();
  }

  void setLoading(bool value) {
    if (_disposed || _loading == value) return;

    _loading = value;
    notifyListeners();
  }

  void setError(String? value) {
    if (_disposed || _error == value) return;

    _error = value;
    notifyListeners();
  }

  void addNotification(AppNotification item) {
    addNotifications([item]);
  }

  void addNotifications(Iterable<AppNotification> items) {
    if (_disposed) return;

    var changed = false;

    for (final item in items) {
      if (item.recipientId != recipientId ||
          item.id.trim().isEmpty ||
          _deletedIds.contains(item.id)) {
        continue;
      }

      final existing = _items[item.id];

      if (existing != null) {
        final chatContentChanged =
            item.category == NotificationCategory.chat &&
            existing.category == NotificationCategory.chat &&
            (existing.title != item.title ||
                existing.message != item.message ||
                existing.senderName != item.senderName ||
                existing.senderImageUrl != item.senderImageUrl);

        if (chatContentChanged) {
          final readAt = existing.readAt ?? item.readAt;

          _items[item.id] = readAt == null ? item : item.markAsRead(readAt);

          changed = true;
        } else if (existing.isUnread && item.isRead) {
          _items[item.id] = existing.markAsRead(item.readAt!);

          changed = true;
        }

        continue;
      }

      _items[item.id] = item;
      changed = true;
    }

    if (changed) _publishChanges();
  }

  AppNotification _maskedChatNotification(AppNotification item) {
    if (item.category != NotificationCategory.chat) {
      return item;
    }

    return AppNotification(
      id: item.id,
      recipientId: item.recipientId,
      sourceId: item.sourceId,
      category: item.category,
      event: item.event,
      priority: item.priority,
      title: 'Chat',
      message: 'New message',
      targetId: item.targetId,
      createdAt: item.createdAt,
      readAt: item.readAt,
    );
  }

  void maskChatPreviews() {
    if (_disposed) return;

    var changed = false;

    for (final entry in _items.entries.toList()) {
      final item = entry.value;

      if (item.category != NotificationCategory.chat) {
        continue;
      }

      if (item.title == 'Chat' &&
          item.message == 'New message' &&
          item.senderName == null &&
          item.senderImageUrl == null) {
        continue;
      }

      _items[entry.key] = _maskedChatNotification(item);
      changed = true;
    }

    if (changed) _publishChanges();
  }

  void markAsRead(String id) {
    if (_disposed) return;

    final item = _items[id];

    if (item == null || item.isRead) return;

    _items[id] = item.markAsRead(DateTime.now());

    _publishChanges();
  }

  void markAllAsRead() {
    if (_disposed) return;

    final now = DateTime.now();
    var changed = false;

    for (final entry in _items.entries.toList()) {
      if (entry.value.isRead) continue;

      _items[entry.key] = entry.value.markAsRead(now);

      changed = true;
    }

    if (changed) _publishChanges();
  }

  void deleteNotification(String id) {
    if (_disposed) return;

    final removed = _items.remove(id);

    if (removed == null) return;

    _deletedIds.add(id);

    _publishChanges();
  }

  @override
  void dispose() {
    _disposed = true;

    _items.clear();
    _deletedIds.clear();

    super.dispose();
  }
}
