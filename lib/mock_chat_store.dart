import 'services/chat_file_service.dart';
import 'package:flutter/foundation.dart';import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';

import 'services/chat_service.dart';
import 'services/member_service.dart' show memberIdFor;

enum ChatMessageType { text, voice, image, document }

enum ChatDeliveryStatus { sent, delivered, read }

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
  final bool isDeleted;
  final bool isForwarded;
  final bool isEdited;
  final DateTime? editedAt;
  final String? replyToMessageId;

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
    this.isDeleted = false,
    this.isForwarded = false,
    this.isEdited = false,
    this.editedAt,
    this.replyToMessageId,
  });
}

class MockChatStore extends ChangeNotifier {
  MockChatStore._();

  static final instance = MockChatStore._();

  final List<MemberChatMessage> _messages = [];

  int _nextId = 1;

  final Map<String, ChatDeliveryStatus> _deliveryStatuses = {};
  final Map<(int, int, String), Set<String>> _readMessages = {};

  ChatDeliveryStatus deliveryStatusFor({required String messageId}) {
    return _deliveryStatuses[messageId] ?? ChatDeliveryStatus.sent;
  }

  bool updateDeliveryStatus(String messageId, ChatDeliveryStatus status) {
    if (!_messages.any((message) => message.id == messageId)) return false;
    if (_deliveryStatuses[messageId] == status) return true;

    _deliveryStatuses[messageId] = status;
    notifyListeners();
    return true;
  }

  bool isMessageRead({
    required int groupId,
    required String conversationId,
    required int readerId,
    required String messageId,
  }) {
    return _readMessages[(readerId, groupId, conversationId)]?.contains(
          messageId,
        ) ??
        false;
  }

  void markConversationRead({
    required int groupId,
    required String conversationId,
    required int readerId,
  }) {
    final incomingIds = _messages
        .where(
          (message) =>
              message.groupId == groupId &&
              message.conversationId == conversationId &&
              message.senderId != readerId,
        )
        .map((message) => message.id);
    final readIds = _readMessages.putIfAbsent((
      readerId,
      groupId,
      conversationId,
    ), () => <String>{});
    final previousCount = readIds.length;
    readIds.addAll(incomingIds);

    if (readIds.length != previousCount) notifyListeners();
  }

  bool deleteMessage({
    required int groupId,
    required String conversationId,
    required String messageId,
  }) {
    final index = _messages.indexWhere(
      (message) =>
          message.id == messageId &&
          message.groupId == groupId &&
          message.conversationId == conversationId,
    );
    if (index < 0) return false;

    _messages.removeAt(index);
    _deliveryStatuses.remove(messageId);
    _messageReactions.remove(messageId);
    _reactionMemberNames.remove(messageId);
    for (final starredMessages in _starredForMembers.values) {
      starredMessages.remove(messageId);
    }
    for (final deletedMessages in _deletedForMembers.values) {
      deletedMessages.remove(messageId);
    }
    for (final readMessages in _readMessages.values) {
      readMessages.remove(messageId);
    }

    final pinKey = (groupId, conversationId);
    if (_pinnedMessages[pinKey] == messageId) {
      _pinnedMessages.remove(pinKey);
    }

    notifyListeners();
    return true;
  }

  String conversationKey({required int memberId, required String contactId}) {
    if (contactId.startsWith('fbteacher:')) {
      return 'fb:${contactId.substring(10)}';
    }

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

  final Map<(int, int, String), int> _clearedBefore = {};

  final Map<int, Set<String>> _deletedForMembers = {};

  void deleteForMe({
    required int memberId,
    required int groupId,
    required String conversationId,
    required Set<String> messageIds,
  }) {
    final visibleIds = messagesFor(
      groupId: groupId,
      conversationId: conversationId,
      viewerId: memberId,
    ).map((message) => message.id).toSet();

    final validIds = messageIds.intersection(visibleIds);

    if (validIds.isEmpty) return;

    final hiddenIds = _deletedForMembers.putIfAbsent(
      memberId,
      () => <String>{},
    );

    hiddenIds.addAll(validIds);

    notifyListeners();
  }

  bool deleteForEveryone({
    required int memberId,
    required int groupId,
    required String conversationId,
    required Set<String> messageIds,
  }) {
    if (messageIds.isEmpty) return false;

    final visibleMessages = messagesFor(
      groupId: groupId,
      conversationId: conversationId,
      viewerId: memberId,
    );

    final targets = visibleMessages
        .where((message) => messageIds.contains(message.id))
        .toList();

    if (targets.length != messageIds.length) {
      return false;
    }

    if (targets.any(
      (message) => message.senderId != memberId || message.isDeleted,
    )) {
      return false;
    }

    for (var index = 0; index < _messages.length; index++) {
      final message = _messages[index];

      if (message.groupId != groupId ||
          message.conversationId != conversationId ||
          !messageIds.contains(message.id)) {
        continue;
      }

      _messages[index] = MemberChatMessage(
        id: message.id,
        groupId: message.groupId,
        senderId: message.senderId,
        senderName: message.senderName,
        conversationId: message.conversationId,
        content: 'This message was deleted',
        type: ChatMessageType.text,
        sentAt: message.sentAt,
        isDeleted: true,
      );
    }

    for (final messageId in messageIds) {
      _messageReactions.remove(messageId);
      _reactionMemberNames.remove(messageId);
    }

    final pinKey = (groupId, conversationId);
    final pinnedId = _pinnedMessages[pinKey];

    if (pinnedId != null && messageIds.contains(pinnedId)) {
      _pinnedMessages.remove(pinKey);
    }

    notifyListeners();

    return true;
  }

  final Map<String, Map<int, String>> _messageReactions = {};

  final Map<String, Map<int, String>> _reactionMemberNames = {};

  bool toggleReaction({
    required int memberId,
    required String memberName,
    required int groupId,
    required String conversationId,
    required String messageId,
    required String emoji,
  }) {
    final reaction = emoji.trim();

    if (reaction.isEmpty || reaction.length > 32) {
      return false;
    }

    final valid = messagesFor(
      groupId: groupId,
      conversationId: conversationId,
      viewerId: memberId,
    ).any((message) => message.id == messageId && !message.isDeleted);

    if (!valid) return false;

    final reactions = _messageReactions.putIfAbsent(
      messageId,
      () => <int, String>{},
    );

    final names = _reactionMemberNames.putIfAbsent(
      messageId,
      () => <int, String>{},
    );

    if (reactions[memberId] == reaction) {
      reactions.remove(memberId);
      names.remove(memberId);
    } else {
      reactions[memberId] = reaction;
      names[memberId] = memberName;
    }

    if (reactions.isEmpty) {
      _messageReactions.remove(messageId);
      _reactionMemberNames.remove(messageId);
    }

    notifyListeners();

    return true;
  }

  Map<int, String> reactionsFor({
    required int memberId,
    required int groupId,
    required String conversationId,
    required String messageId,
  }) {
    final valid = messagesFor(
      groupId: groupId,
      conversationId: conversationId,
      viewerId: memberId,
    ).any((message) => message.id == messageId && !message.isDeleted);

    if (!valid) return const <int, String>{};

    return Map<int, String>.unmodifiable(
      _messageReactions[messageId] ?? const <int, String>{},
    );
  }

  String? memberReaction({
    required int memberId,
    required int groupId,
    required String conversationId,
    required String messageId,
  }) {
    return reactionsFor(
      memberId: memberId,
      groupId: groupId,
      conversationId: conversationId,
      messageId: messageId,
    )[memberId];
  }

  Map<String, int> reactionCounts({
    required int memberId,
    required int groupId,
    required String conversationId,
    required String messageId,
  }) {
    final counts = <String, int>{};

    final reactions = reactionsFor(
      memberId: memberId,
      groupId: groupId,
      conversationId: conversationId,
      messageId: messageId,
    );

    for (final emoji in reactions.values) {
      counts[emoji] = (counts[emoji] ?? 0) + 1;
    }

    return Map<String, int>.unmodifiable(counts);
  }

  String? reactionMemberName({
    required int memberId,
    required int groupId,
    required String conversationId,
    required String messageId,
    required int reactorId,
  }) {
    final reactions = reactionsFor(
      memberId: memberId,
      groupId: groupId,
      conversationId: conversationId,
      messageId: messageId,
    );

    if (!reactions.containsKey(reactorId)) return null;

    return _reactionMemberNames[messageId]?[reactorId];
  }

  final Map<(int, String), String> _pinnedMessages = {};

  MemberChatMessage? pinnedMessageFor({
    required int memberId,
    required int groupId,
    required String conversationId,
  }) {
    final messageId = _pinnedMessages[(groupId, conversationId)];

    if (messageId == null) return null;

    final messages = messagesFor(
      groupId: groupId,
      conversationId: conversationId,
      viewerId: memberId,
    );

    for (final message in messages) {
      if (message.id == messageId && !message.isDeleted) {
        return message;
      }
    }

    return null;
  }

  bool pinMessage({
    required int memberId,
    required int groupId,
    required String conversationId,
    required String messageId,
  }) {
    final messages = messagesFor(
      groupId: groupId,
      conversationId: conversationId,
      viewerId: memberId,
    );

    final valid = messages.any(
      (message) => message.id == messageId && !message.isDeleted,
    );

    if (!valid) return false;

    final key = (groupId, conversationId);

    if (_pinnedMessages[key] == messageId) return true;

    _pinnedMessages[key] = messageId;

    notifyListeners();

    return true;
  }

  bool unpinMessage({
    required int memberId,
    required int groupId,
    required String conversationId,
    required String messageId,
  }) {
    final pinned = pinnedMessageFor(
      memberId: memberId,
      groupId: groupId,
      conversationId: conversationId,
    );

    if (pinned == null || pinned.id != messageId) {
      return false;
    }

    _pinnedMessages.remove((groupId, conversationId));

    notifyListeners();

    return true;
  }

  bool isPinned({
    required int memberId,
    required int groupId,
    required String conversationId,
    required String messageId,
  }) {
    return pinnedMessageFor(
          memberId: memberId,
          groupId: groupId,
          conversationId: conversationId,
        )?.id ==
        messageId;
  }

  final Map<int, Set<String>> _starredForMembers = {};

  bool isStarred({required int memberId, required String messageId}) {
    return _starredForMembers[memberId]?.contains(messageId) ?? false;
  }

  bool setMessagesStarred({
    required int memberId,
    required int groupId,
    required String conversationId,
    required Set<String> messageIds,
    required bool starred,
  }) {
    if (messageIds.isEmpty) return false;

    final validIds =
        messagesFor(
              groupId: groupId,
              conversationId: conversationId,
              viewerId: memberId,
            )
            .where(
              (message) =>
                  !message.isDeleted && messageIds.contains(message.id),
            )
            .map((message) => message.id)
            .toSet();

    if (validIds.length != messageIds.length) {
      return false;
    }

    final memberStars = _starredForMembers.putIfAbsent(
      memberId,
      () => <String>{},
    );

    if (starred) {
      memberStars.addAll(validIds);
    } else {
      memberStars.removeAll(validIds);
    }

    notifyListeners();
    return true;
  }

  List<MemberChatMessage> starredMessagesFor({
    required int memberId,
    required int groupId,
    required String conversationId,
  }) {
    return messagesFor(
          groupId: groupId,
          conversationId: conversationId,
          viewerId: memberId,
        )
        .where(
          (message) =>
              !message.isDeleted &&
              isStarred(memberId: memberId, messageId: message.id),
        )
        .toList();
  }

  int? clearChat({
    required int memberId,
    required int groupId,
    required String conversationId,
  }) {
    final key = (memberId, groupId, conversationId);
    final previous = _clearedBefore[key];
    _clearedBefore[key] = _nextId - 1;
    notifyListeners();
    return previous;
  }

  void restoreClearedBefore({
    required int memberId,
    required int groupId,
    required String conversationId,
    required int? previous,
  }) {
    final key = (memberId, groupId, conversationId);
    if (previous == null) {
      _clearedBefore.remove(key);
    } else {
      _clearedBefore[key] = previous;
    }
    notifyListeners();
  }

  List<MemberChatMessage> messagesFor({
    required int groupId,
    required String conversationId,
    int? viewerId,
  }) {
    final clearedBefore = viewerId == null
        ? 0
        : _clearedBefore[(viewerId, groupId, conversationId)] ?? 0;

    return _messages.where((message) {
      if (message.groupId != groupId ||
          message.conversationId != conversationId) {
        return false;
      }

      if (viewerId != null &&
          (_deletedForMembers[viewerId]?.contains(message.id) ?? false)) {
        return false;
      }

      if (clearedBefore == 0) return true;

      final messageNumber = int.tryParse(message.id.split('_').last) ?? 0;

      return messageNumber > clearedBefore;
    }).toList();
  }

  int forwardMessages({
    required int memberId,
    required String memberName,
    required int groupId,
    required String sourceConversationId,
    required Set<String> messageIds,
    required Set<String> targetConversationIds,
  }) {
    if (messageIds.isEmpty || targetConversationIds.isEmpty) {
      return 0;
    }

    if (targetConversationIds.any((id) => id.trim().isEmpty)) {
      return 0;
    }

    final originals =
        messagesFor(
              groupId: groupId,
              conversationId: sourceConversationId,
              viewerId: memberId,
            )
            .where(
              (message) =>
                  messageIds.contains(message.id) && !message.isDeleted,
            )
            .toList();

    if (originals.length != messageIds.length) {
      return 0;
    }

    for (final message in originals) {
      if (message.type != ChatMessageType.text) {
        final bytes = message.attachmentBytes;

        if (bytes == null ||
            bytes.isEmpty ||
            bytes.length > 10 * 1024 * 1024 ||
            (message.fileName ?? '').trim().isEmpty) {
          return 0;
        }
      }
    }

    final forwarded = <MemberChatMessage>[];

    for (final targetId in targetConversationIds) {
      for (final original in originals) {
        forwarded.add(
          MemberChatMessage(
            id: 'message_${_nextId++}',
            groupId: groupId,
            senderId: memberId,
            senderName: memberName,
            conversationId: targetId,
            content: original.content,
            type: original.type,
            sentAt: DateTime.now(),
            attachmentBytes: original.attachmentBytes == null
                ? null
                : Uint8List.fromList(original.attachmentBytes!),
            fileName: original.fileName,
            isForwarded: true,
          ),
        );
      }
    }

    _messages.addAll(forwarded);

    notifyListeners();

    return forwarded.length;
  }

  void sendAttachment({
    required int groupId,
    required int senderId,
    required String senderName,
    required String conversationId,
    required String fileName,
    required Uint8List bytes,
    required ChatMessageType type,
    String? replyToMessageId,
    ChatDeliveryStatus deliveryStatus = ChatDeliveryStatus.sent,
  }) {
    if (bytes.isEmpty || fileName.trim().isEmpty) return;

    if (type == ChatMessageType.text) {
      throw ArgumentError('Invalid attachment type');
    }

    if (bytes.length > 10 * 1024 * 1024) {
      throw ArgumentError('Attachment exceeds 10 MB');
    }

    String? validReplyId;

    if (replyToMessageId != null) {
      final exists = messagesFor(
        groupId: groupId,
        conversationId: conversationId,
        viewerId: senderId,
      ).any((item) => item.id == replyToMessageId && !item.isDeleted);

      if (exists) {
        validReplyId = replyToMessageId;
      }
    }

    if (conversationId.startsWith('fb:')) {
      if (bytes.length > kMaxChatFileBytes) {
        throw ArgumentError('Attachment exceeds 2 MB');
      }
      sendChatFile(
        otherEmail: conversationId.substring(3),
        senderName: senderName,
        fileName: fileName,
        bytes: bytes,
        fileType: type.name,
        replyTo: validReplyId?.replaceFirst('fs_', ''),
      ).catchError((Object e) {
        debugPrint('Chat file: $e');
      });
      return;
    }

    final message = MemberChatMessage(
      id: 'message_${_nextId++}',
      groupId: groupId,
      senderId: senderId,
      senderName: senderName,
      conversationId: conversationId,
      content: fileName,
      type: type,
      replyToMessageId: validReplyId,
      sentAt: DateTime.now(),
      attachmentBytes: Uint8List.fromList(bytes),
      fileName: fileName,
    );
    _messages.add(message);
    _deliveryStatuses[message.id] = deliveryStatus;

    notifyListeners();
  }

  bool editMessage({
    required int memberId,
    required int groupId,
    required String conversationId,
    required String messageId,
    required String newText,
  }) {
    final text = newText.trim();

    if (text.isEmpty) return false;

    final visibleMessages = messagesFor(
      groupId: groupId,
      conversationId: conversationId,
      viewerId: memberId,
    );

    final canEdit = visibleMessages.any(
      (message) =>
          message.id == messageId &&
          message.senderId == memberId &&
          message.type == ChatMessageType.text &&
          !message.isDeleted,
    );

    if (!canEdit) return false;

    final index = _messages.indexWhere(
      (message) =>
          message.id == messageId &&
          message.groupId == groupId &&
          message.conversationId == conversationId &&
          message.senderId == memberId &&
          message.type == ChatMessageType.text &&
          !message.isDeleted,
    );

    if (index < 0) return false;

    final original = _messages[index];

    if (original.content == text) {
      return true;
    }

    _messages[index] = MemberChatMessage(
      id: original.id,
      groupId: original.groupId,
      senderId: original.senderId,
      senderName: original.senderName,
      conversationId: original.conversationId,
      content: text,
      type: original.type,
      sentAt: original.sentAt,
      attachmentBytes: original.attachmentBytes,
      fileName: original.fileName,
      isDeleted: original.isDeleted,
      isForwarded: original.isForwarded,
      isEdited: true,
      editedAt: DateTime.now(),
      replyToMessageId: original.replyToMessageId,
    );

    notifyListeners();

    return true;
  }

  void sendText({
    required int groupId,
    required int senderId,
    required String senderName,
    required String conversationId,
    required String text,
    String? replyToMessageId,
    ChatDeliveryStatus deliveryStatus = ChatDeliveryStatus.sent,
  }) {
    final message = text.trim();

    if (message.isEmpty) return;
    if (conversationId.startsWith('fb:')) {
      _sendToFirebase(conversationId, senderName, message, replyToMessageId);
      return;
    }

    String? validReplyId;

    if (replyToMessageId != null) {
      final exists = messagesFor(
        groupId: groupId,
        conversationId: conversationId,
        viewerId: senderId,
      ).any((item) => item.id == replyToMessageId && !item.isDeleted);

      if (exists) {
        validReplyId = replyToMessageId;
      }
    }

    final newMessage = MemberChatMessage(
      id: 'message_${_nextId++}',
      groupId: groupId,
      senderId: senderId,
      senderName: senderName,
      conversationId: conversationId,
      content: message,
      type: ChatMessageType.text,
      replyToMessageId: validReplyId,
      sentAt: DateTime.now(),
    );
    _messages.add(newMessage);
    _deliveryStatuses[newMessage.id] = deliveryStatus;

    notifyListeners();
  }
  // ---- Firebase sync (text messages with accepted teachers) ----

  final Map<String, StreamSubscription<List<FbChatMessage>>> _fsSubs = {};
  String? _syncUser;

  void _resetSync() {
    for (final sub in _fsSubs.values) {
      sub.cancel();
    }
    _fsSubs.clear();
    _messages.removeWhere((m) => m.id.startsWith('fs_'));
  }

  final Set<String> _openFbChats = {};
  final Map<String, List<FbChatMessage>> _fbDocs = {};
  final Set<String> _acked = {};

  /// Called when a chat screen opens: incoming messages become "read".
  void openFbChat(String conversationId) {
    if (!conversationId.startsWith('fb:')) return;
    _openFbChats.add(conversationId);
    final me = FirebaseAuth.instance.currentUser?.email?.toLowerCase();
    if (me != null) _ackIncoming(conversationId.substring(3), me);
  }

  void closeFbChat(String conversationId) {
    _openFbChats.remove(conversationId);
  }

  void _ackIncoming(String other, String me) {
    final docs = _fbDocs[other] ?? const <FbChatMessage>[];
    final read = _openFbChats.contains('fb:$other');
    final ids = <String>[];
    for (final d in docs) {
      if (d.senderEmail == me) continue;
      if (read ? d.readAt != null : d.deliveredAt != null) continue;
      if (!_acked.add('${d.id}:${read ? 'r' : 'd'}')) continue;
      ids.add(d.id);
    }
    if (ids.isEmpty) return;
    markChatSeen(other, ids, read: read).catchError((Object e) {
      debugPrint('Chat ack: $e');
    });
  }

  final Map<String, Uint8List> _fileBytes = {};
  final Set<String> _loadingFiles = {};

  Future<void> _loadFiles(String other, List<FbChatMessage> docs) async {
    for (final d in docs) {
      if (d.fileType == null || _fileBytes.containsKey(d.id)) continue;
      if (!_loadingFiles.add(d.id)) continue;
      try {
        final bytes = await loadChatFile(otherEmail: other, messageId: d.id);
        if (bytes.isEmpty) continue;
        _fileBytes[d.id] = bytes;
        for (var i = 0; i < _messages.length; i++) {
          final m = _messages[i];
          if (m.id != 'fs_${d.id}') continue;
          _messages[i] = MemberChatMessage(
            id: m.id,
            groupId: m.groupId,
            senderId: m.senderId,
            senderName: m.senderName,
            conversationId: m.conversationId,
            content: m.content,
            type: ChatMessageType.values.byName(d.fileType!),
            replyToMessageId: m.replyToMessageId,
            sentAt: m.sentAt,
            attachmentBytes: bytes,
            fileName: d.fileName,
          );
        }
        notifyListeners();
      } catch (e) {
        debugPrint('Chat file load: $e');
      } finally {
        _loadingFiles.remove(d.id);
      }
    }
  }

  /// Starts listening to the chat with [teacherEmail].
  void startFirebaseSync({required String teacherEmail, required int groupId}) {
    final me = FirebaseAuth.instance.currentUser?.email?.toLowerCase();
    if (me == null) return;

    if (_syncUser != me) {
      _resetSync();
      _syncUser = me;
      notifyListeners();
    }

    final other = teacherEmail.trim().toLowerCase();
    final subKey = '$other|$groupId';
    if (_fsSubs.containsKey(subKey)) return;

    final conversationId = 'fb:$other';
    final myId = memberIdFor(me);

    _fsSubs[subKey] = watchChat(other).listen(
      (docs) {
        _messages.removeWhere(
          (m) =>
              m.groupId == groupId &&
              m.conversationId == conversationId &&
              m.id.startsWith('fs_'),
        );
        for (final d in docs) {
          _messages.add(
            MemberChatMessage(
              id: 'fs_${d.id}',
              groupId: groupId,
              senderId: d.senderEmail == me ? myId : memberIdFor(d.senderEmail),
              senderName: d.senderName,
              conversationId: conversationId,
              content: d.text,
              type: _fileBytes[d.id] == null
                  ? ChatMessageType.text
                  : ChatMessageType.values.byName(d.fileType!),
              attachmentBytes: _fileBytes[d.id],
              fileName: d.fileName,
              sentAt: d.sentAt,
              replyToMessageId: d.replyTo == null ? null : 'fs_${d.replyTo}',
            ),
          );
        }
        for (final d in docs) {
          _deliveryStatuses['fs_${d.id}'] = d.readAt != null
              ? ChatDeliveryStatus.read
              : d.deliveredAt != null
              ? ChatDeliveryStatus.delivered
              : ChatDeliveryStatus.sent;
        }
        _fbDocs[other] = docs;
        _loadFiles(other, docs);
        _ackIncoming(other, me);
        _messages.sort((a, b) => a.sentAt.compareTo(b.sentAt));
        notifyListeners();
      },
      onError: (Object e) => debugPrint('Chat sync: $e'),
    );
  }

  Future<void> _sendToFirebase(
    String conversationId,
    String senderName,
    String text,
    String? replyToMessageId,
  ) async {
    final other = conversationId.substring(3);
    final replyTo =
        (replyToMessageId != null && replyToMessageId.startsWith('fs_'))
        ? replyToMessageId.substring(3)
        : null;
    try {
      await sendChatText(
        otherEmail: other,
        senderName: senderName,
        text: text,
        replyTo: replyTo,
      );
    } catch (e) {
      debugPrint('Chat send: $e');
    }
  }
}
