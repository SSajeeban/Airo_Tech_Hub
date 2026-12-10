import '../chat_bell.dart';
import '../models/app_notification.dart';

class ChatNotificationAdapter {
  const ChatNotificationAdapter._();

  static String notificationId({
    required String senderEmail,
    required String messageId,
  }) {
    final sender = Uri.encodeComponent(senderEmail.trim().toLowerCase());

    final message = Uri.encodeComponent(messageId);

    return 'chat:$sender:$message';
  }

  static List<AppNotification> fromUnreadMessages({
    required String recipientId,
    required Iterable<UnreadChat> messages,
  }) {
    if (recipientId.trim().isEmpty) {
      return const [];
    }

    final notifications = <String, AppNotification>{};

    for (final message in messages) {
      final email = message.email.trim().toLowerCase();
      final messageId = message.messageId;

      if (email.isEmpty || messageId == null || messageId.trim().isEmpty) {
        continue;
      }

      final id = notificationId(senderEmail: email, messageId: messageId);

      final senderName = message.name.trim().isEmpty
          ? email
          : message.name.trim();

      notifications[id] = AppNotification(
        id: id,
        recipientId: recipientId,
        sourceId: messageId,
        category: NotificationCategory.chat,
        event: NotificationEvent.chatMessage,
        title: senderName,
        message: message.text,
        senderName: senderName,
        targetId: email,
        createdAt: message.sentAt,
      );
    }

    final result = notifications.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return List.unmodifiable(result);
  }
}
