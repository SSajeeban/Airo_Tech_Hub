import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../chat_bell.dart';
import '../models/app_notification.dart';
import 'app_notification_store.dart';
import 'chat_notification_adapter.dart';

class ChatNotificationBinding {
  ChatNotificationBinding({required this.store});

  final AppNotificationStore store;

  final ChatHub _hub = ChatHub.instance;

  StreamSubscription<User?>? _authSubscription;

  bool _started = false;
  bool _disposed = false;

  bool get _hasValidSession {
    if (Firebase.apps.isEmpty) return false;

    final user = FirebaseAuth.instance.currentUser;

    return user != null && user.emailVerified && user.uid == store.recipientId;
  }

  Future<void> start() async {
    if (_started || _disposed || !_hasValidSession) {
      return;
    }

    _started = true;

    await store.initialize();

    if (_disposed || !_hasValidSession) {
      _started = false;
      return;
    }

    if (!store.isInitialized) {
      _started = false;
      return;
    }

    _authSubscription = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user == null || user.uid != store.recipientId) {
        dispose();
      }
    });

    _hub.addListener(_syncNotifications);

    _syncNotifications();
  }

  void _syncNotifications() {
    if (_disposed || !_started || !_hasValidSession) {
      return;
    }

    final notifications = ChatNotificationAdapter.fromUnreadMessages(
      recipientId: store.recipientId,
      messages: _hub.unread,
    );

    store.addNotifications(notifications);

    _syncReadStatus();
  }

  void _syncReadStatus() {
    if (_disposed || !_hasValidSession) return;

    final unreadChats = store
        .filtered(NotificationCategory.chat)
        .where((item) => item.isUnread)
        .toList();

    for (final item in unreadChats) {
      final senderEmail = item.targetId;

      if (senderEmail == null || senderEmail.isEmpty) {
        continue;
      }

      final isRead = _hub.isIncomingMessageRead(
        recipientId: store.recipientId,
        senderEmail: senderEmail,
        messageId: item.sourceId,
      );

      if (isRead) {
        store.markAsRead(item.id);
      }
    }
  }

  void dispose() {
    if (_disposed) return;

    _disposed = true;

    _hub.removeListener(_syncNotifications);

    final subscription = _authSubscription;

    if (subscription != null) {
      unawaited(subscription.cancel());
    }

    _authSubscription = null;
  }
}
