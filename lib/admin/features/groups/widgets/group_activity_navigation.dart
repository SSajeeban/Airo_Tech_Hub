import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import 'group_action_tile.dart';

const groupActivityLibrarySource = 'group-actions';

enum GroupActivityAction {
  uploadFile('Upload file'),
  addMembers('Add members'),
  createQuiz('Create Quiz'),
  scheduleMeeting('Schedule Meeting'),
  classSchedule('Class Schedule');

  const GroupActivityAction(this.label);

  final String label;
}

void openGroupActivity(
  BuildContext context,
  String groupId,
  GroupActivityAction action,
) {
  switch (action) {
    case GroupActivityAction.uploadFile:
      context.push(
        '/app/library?groupId=${Uri.encodeQueryComponent(groupId)}',
        extra: groupActivityLibrarySource,
      );
    case GroupActivityAction.addMembers:
      context.push('/app/groups/$groupId/manage');
    case GroupActivityAction.createQuiz:
      context.push('/app/groups/$groupId/quizzes');
    case GroupActivityAction.scheduleMeeting:
      context.push('/app/groups/$groupId/meetings');
    case GroupActivityAction.classSchedule:
      context.push('/app/groups/$groupId/schedule');
  }
}

class GroupActivityNavigation extends StatelessWidget {
  const GroupActivityNavigation({
    super.key,
    required this.groupId,
    required this.currentAction,
  });

  final String groupId;
  final GroupActivityAction currentAction;

  @override
  Widget build(BuildContext context) {
    final otherActions = GroupActivityAction.values
        .where((action) => action != currentAction)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < otherActions.length; index++) ...[
          if (index > 0) const SizedBox(height: 12),
          GroupActionTile(
            label: otherActions[index].label,
            onTap: () =>
                openGroupActivity(context, groupId, otherActions[index]),
          ),
        ],
      ],
    );
  }
}
