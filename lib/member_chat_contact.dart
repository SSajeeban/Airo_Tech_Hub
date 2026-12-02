import 'mock_data.dart';

enum ChatContactType { teacher, student, group }

class MemberChatContact {
  final String id;
  final String name;
  final ChatContactType type;
  final String? photoBase64;
  final String? photoUrl;

  const MemberChatContact({
    required this.id,
    required this.name,
    required this.type,
    this.photoBase64,
    this.photoUrl,
  });

  static List<MemberChatContact> forGroup({
    required int memberId,
    required Group group,
  }) {
    final memberIds = MockDb.memberships
        .where((item) => item.groupId == group.id)
        .map((item) => item.memberId)
        .toSet();

    if (!memberIds.contains(memberId)) {
      return [];
    }

    return [
      MemberChatContact(
        id: 'teacher:${group.id}',
        name: group.teacher,
        type: ChatContactType.teacher,
      ),
      MemberChatContact(
        id: 'group:${group.id}',
        name: group.name,
        type: ChatContactType.group,
      ),
      ...MockDb.members
          .where(
            (member) => memberIds.contains(member.id) && member.id != memberId,
          )
          .map(
            (member) => MemberChatContact(
              id: 'student:${member.id}',
              name: member.name,
              type: ChatContactType.student,
            ),
          ),
    ];
  }
}
