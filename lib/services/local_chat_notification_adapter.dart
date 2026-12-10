import '../mock_chat_store.dart';
import '../models/app_notification.dart';

class LocalChatNotificationAdapter {
  const LocalChatNotificationAdapter._();

  static List<AppNotification> collect({
    required String recipientId,
    required int memberId,
    required int groupId,
    required String contactId,
    required String conversationId,
    required String contactName,
    required bool isLocked,
    required String Function(String value) translate,
  }) {
    if (recipientId.isEmpty ||
        contactId.isEmpty ||
        conversationId.isEmpty ||
        conversationId.startsWith('fb:')) {
      return const [];
    }

    final store = MockChatStore.instance;
    final items = <AppNotification>[];

    final messages = store.messagesFor(
      groupId: groupId,
      conversationId: conversationId,
      viewerId: memberId,
    );

    for (final message in messages) {
      if (message.senderId == memberId || message.isDeleted) {
        continue;
      }

      final isRead = store.isMessageRead(
        groupId: groupId,
        conversationId: conversationId,
        readerId: memberId,
        messageId: message.id,
      );

      final String preview;

      if (isLocked) {
        preview = translate('New message');
      } else {
        switch (message.type) {
          case ChatMessageType.text:
            preview = message.content;
            break;
          case ChatMessageType.voice:
            preview = translate('Voice message');
            break;
          case ChatMessageType.image:
            preview = translate('Photo');
            break;
          case ChatMessageType.document:
            preview = translate('Document');
            break;
        }
      }

      final senderName = isLocked
          ? null
          : message.senderName.trim().isEmpty
          ? contactName
          : message.senderName;

      final timestamp = message.sentAt.toUtc().microsecondsSinceEpoch;

      final notificationId =
          'local_chat:$groupId:'
          '${Uri.encodeComponent(conversationId)}:'
          '${Uri.encodeComponent(message.id)}:$timestamp';

      items.add(
        AppNotification(
          id: notificationId,
          recipientId: recipientId,
          sourceId: message.id,
          category: NotificationCategory.chat,
          event: NotificationEvent.chatMessage,
          title: isLocked ? translate('Locked chat') : contactName,
          message: preview,
          senderName: senderName,
          targetId: contactId,
          createdAt: message.sentAt,
          readAt: isRead ? DateTime.now() : null,
        ),
      );
    }

    items.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return List.unmodifiable(items);
  }
}
