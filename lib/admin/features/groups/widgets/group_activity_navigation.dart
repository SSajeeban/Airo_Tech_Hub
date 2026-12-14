import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import 'group_action_tile.dart';

const groupActivityLibrarySource = 'group-actions';

enum GroupActivityAction {
  uploadFile('Upload file'),
  classSchedule('Class Schedule'),
  scheduleMeeting('Schedule Meeting'),
  createQuiz('Create Quiz'),
  addMembers('Add members');

  const GroupActivityAction(this.label);

  final String label;
}

extension GroupActivityActionIcon on GroupActivityAction {
  IconData get icon => switch (this) {
    GroupActivityAction.uploadFile => Icons.folder_outlined,
    GroupActivityAction.addMembers => Icons.person_add_alt_1_outlined,
    GroupActivityAction.createQuiz => Icons.quiz_outlined,
    GroupActivityAction.scheduleMeeting => Icons.video_call_outlined,
    GroupActivityAction.classSchedule => Icons.schedule_outlined,
  };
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
    this.currentContent,
    this.showOtherActions = true,
  });

  final String groupId;
  final GroupActivityAction currentAction;
  final Widget? currentContent;
  final bool showOtherActions;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (final action in GroupActivityAction.values) {
      final Widget? child;
      if (action == currentAction) {
        child = currentContent;
      } else if (showOtherActions) {
        child = GroupActionTile(
          label: action.label,
          icon: action.icon,
          onTap: () => openGroupActivity(context, groupId, action),
        );
      } else {
        child = null;
      }

      if (child == null) continue;
      if (children.isNotEmpty) children.add(const SizedBox(height: 12));
      children.add(child);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}
