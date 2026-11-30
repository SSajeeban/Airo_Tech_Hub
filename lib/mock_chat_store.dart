import 'package:flutter/foundation.dart';

enum ChatMessageType { text, voice, image, document }

class MemberChatMessage {
  final String id;
  final int groupId;
  final int senderId;
  final String senderName;
  final String conversationId;
  final String content;
  final ChatMessageType type;
  final DateTime sentAt;
  final Uint8List? attachmentBytes;
  final String? fileName;

  const MemberChatMessage({
    required this.id,
    required this.groupId,
    required this.senderId,
    required this.senderName,
    required this.conversationId,
    required this.content,
    required this.type,
    required this.sentAt,
    this.attachmentBytes,
    this.fileName,
  });
}

class MockChatStore extends ChangeNotifier {
  MockChatStore._();

  static final instance = MockChatStore._();

  final List<MemberChatMessage> _messages = [];

  int _nextId = 1;

  String conversationKey({required int memberId, required String contactId}) {
    if (contactId.startsWith('group:')) {
      return contactId;
    }

    if (contactId.startsWith('student:')) {
      final otherId = int.parse(contactId.split(':').last);
      final ids = [memberId, otherId]..sort();

      return 'private:${ids[0]}:${ids[1]}';
    }

    return 'private:$memberId:$contactId';
  }

  List<MemberChatMessage> messagesFor({
    required int groupId,
    required String conversationId,
  }) {
    return _messages
        .where(
          (message) =>
              message.groupId == groupId &&
              message.conversationId == conversationId,
        )
        .toList();
  }

  void sendAttachment({
    required int groupId,
    required int senderId,
    required String senderName,
    required String conversationId,
    required String fileName,
    required Uint8List bytes,
    required ChatMessageType type,
  }) {
    if (bytes.isEmpty || fileName.trim().isEmpty) return;

    if (type == ChatMessageType.text) {
      throw ArgumentError('Invalid attachment type');
    }

    if (bytes.length > 10 * 1024 * 1024) {
      throw ArgumentError('Attachment exceeds 10 MB');
    }

    _messages.add(
      MemberChatMessage(
        id: 'message_${_nextId++}',
        groupId: groupId,
        senderId: senderId,
        senderName: senderName,
        conversationId: conversationId,
        content: fileName,
        type: type,
        sentAt: DateTime.now(),
        attachmentBytes: Uint8List.fromList(bytes),
        fileName: fileName,
      ),
    );

    notifyListeners();
  }

  void sendText({
    required int groupId,
    required int senderId,
    required String senderName,
    required String conversationId,
    required String text,
  }) {
    final message = text.trim();

    if (message.isEmpty) return;

    _messages.add(
      MemberChatMessage(
        id: 'message_${_nextId++}',
        groupId: groupId,
        senderId: senderId,
        senderName: senderName,
        conversationId: conversationId,
        content: message,
        type: ChatMessageType.text,
        sentAt: DateTime.now(),
      ),
    );

    notifyListeners();
  }
}
