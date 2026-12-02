import 'mock_data.dart';
import 'member_chat_contact.dart';
import 'chat_contact_store.dart';
import 'chat_group_store.dart';
import 'chat_block_store.dart';
import 'mock_chat_store.dart';

class ChatForwardContactService {
  ChatForwardContactService._();

  static Future<List<MemberChatContact>> load({
    required int memberId,
    required int groupId,
  }) async {
    Group? currentGroup;

    for (final group in MockDb.groups) {
      if (group.id == groupId) {
        currentGroup = group;
        break;
      }
    }

    if (currentGroup == null) {
      return [];
    }

    final isMember = MockDb.memberships.any(
      (membership) =>
          membership.memberId == memberId && membership.groupId == groupId,
    );

    if (!isMember) {
      return [];
    }

    final classContacts = MemberChatContact.forGroup(
      memberId: memberId,
      group: currentGroup,
    );

    final savedContacts = await ChatContactStore.load(memberId);

    final savedGroups = await ChatGroupStore.load(
      memberId: memberId,
      classGroupId: groupId,
    );

    final allContacts = <MemberChatContact>[
      ...classContacts,
      ...savedGroups.map(
        (group) => MemberChatContact(
          id: group.id,
          name: group.name,
          type: ChatContactType.group,
          photoBase64: group.photoBase64,
        ),
      ),
      ...savedContacts.map(
        (contact) => MemberChatContact(
          id: 'saved:${contact.phone}',
          name: contact.name,
          type: ChatContactType.student,
        ),
      ),
    ];

    final uniqueContacts = <String, MemberChatContact>{};

    for (final contact in allContacts) {
      final blocked = await ChatBlockStore.isBlocked(
        memberId: memberId,
        contactId: contact.id,
      );

      if (blocked) continue;

      uniqueContacts.putIfAbsent(contact.id, () => contact);
    }

    final contacts = uniqueContacts.values.toList();

    final store = MockChatStore.instance;
    final latestTimes = <String, int>{};

    for (final contact in contacts) {
      final messages = store.messagesFor(
        groupId: groupId,
        viewerId: memberId,
        conversationId: store.conversationKey(
          memberId: memberId,
          contactId: contact.id,
        ),
      );

      latestTimes[contact.id] = messages.isEmpty
          ? 0
          : messages.last.sentAt.millisecondsSinceEpoch;
    }

    contacts.sort((a, b) {
      final aTime = latestTimes[a.id] ?? 0;
      final bTime = latestTimes[b.id] ?? 0;

      final recentOrder = bTime.compareTo(aTime);

      if (recentOrder != 0) {
        return recentOrder;
      }

      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    return contacts;
  }
}
