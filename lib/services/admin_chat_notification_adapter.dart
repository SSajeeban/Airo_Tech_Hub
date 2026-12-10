import '../models/app_notification.dart';
import 'local_chat_notification_adapter.dart';

class AdminChatNotificationAdapter {
  const AdminChatNotificationAdapter._();

  static List<AppNotification> collect({
    required String recipientId,
    required int adminId,
    required int groupId,
    required String contactId,
    required String conversationId,
    required String contactName,
    required String Function(String) translate,
  }) {
    if (recipientId.isEmpty ||
        contactId.isEmpty ||
        conversationId.isEmpty ||
        conversationId.startsWith('fb:')) {
      return const [];
    }

    return LocalChatNotificationAdapter.collect(
      recipientId: recipientId,
      memberId: adminId,
      groupId: groupId,
      contactId: contactId,
      conversationId: conversationId,
      contactName: contactName,
      isLocked: true,
      translate: (value) {
        if (value == 'Locked chat') {
          return translate('Chat');
        }

        return translate(value);
      },
    );
  }
}
