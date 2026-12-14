import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/localization/admin_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../models/app_models.dart';
import '../../library/screens/library_screen.dart';
import 'group_class_schedule_screen.dart';
import 'group_detail_screen.dart';
import 'group_meetings_screen.dart';
import 'group_quiz_screen.dart';
import '../widgets/group_activity_navigation.dart';

class GroupActionsScreen extends ConsumerStatefulWidget {
  const GroupActionsScreen({super.key, required this.groupId});

  final String groupId;

  @override
  ConsumerState<GroupActionsScreen> createState() => _GroupActionsScreenState();
}

class _GroupActionsScreenState extends ConsumerState<GroupActionsScreen> {
  GroupActivityAction? _selectedAction;

  Widget _buildInlineActivity(GroupModel group, GroupActivityAction action) {
    switch (action) {
      case GroupActivityAction.uploadFile:
        return LibraryScreen(
          key: ValueKey('inline-group-action-${action.name}'),
          embedded: true,
          groupId: group.id,
        );
      case GroupActivityAction.classSchedule:
        return GroupClassScheduleScreen(
          key: ValueKey('inline-group-action-${action.name}'),
          groupId: group.id,
          embedded: true,
        );
      case GroupActivityAction.scheduleMeeting:
        return GroupMeetingsScreen(
          key: ValueKey('inline-group-action-${action.name}'),
          groupId: group.id,
          embedded: true,
        );
      case GroupActivityAction.createQuiz:
        return GroupQuizScreen(
          key: ValueKey('inline-group-action-${action.name}'),
          groupId: group.id,
          embedded: true,
        );
      case GroupActivityAction.addMembers:
        return GroupDetailScreen(
          key: ValueKey('inline-group-action-${action.name}'),
          groupId: group.id,
          embedded: true,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final group = ref
        .watch(groupsProvider)
        .where((group) => group.id == widget.groupId)
        .firstOrNull;
    final language = ref.watch(languageProvider);

    if (group == null) {
      return Center(
        child: TextButton(
          onPressed: () => context.go('/app/groups'),
          child: const Text('Group not found. Back to groups'),
        ),
      );
    }

    String groupField(String name) {
      for (final entry in group.customFields.entries) {
        if (entry.key.trim().toLowerCase() == name.toLowerCase() &&
            entry.value.trim().isNotEmpty) {
          return entry.value.trim();
        }
      }
      return '';
    }

    final subject = groupField('Subject');
    final grade = groupField('Grade');

    return ColoredBox(
      key: const ValueKey('group-actions-background'),
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      key: const ValueKey('group-activities-summary'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 18,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Row(
                        children: [
                          const CircleAvatar(
                            radius: 31,
                            backgroundColor: Colors.white,
                            child: Icon(
                              Icons.person_outline_rounded,
                              color: AppColors.accent,
                              size: 30,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  subject.isEmpty ? group.name : subject,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${adminUiText(language, english: 'Grade', tamil: 'தரம்', sinhala: 'ශ්‍රේණිය')}: ${grade.isEmpty ? '—' : grade}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    for (final action in GroupActivityAction.values)
                      if (_selectedAction == action)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _buildInlineActivity(group, action),
                        )
                      else
                        _GroupActivityTile(
                          action: action,
                          onTap: () => setState(() => _selectedAction = action),
                        ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GroupActivityTile extends StatelessWidget {
  const _GroupActivityTile({required this.action, required this.onTap});

  final GroupActivityAction action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceColor = isDark
        ? AppColors.surfaceDark
        : const Color(0xFFF1F5F9);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(
        color: isDark ? AppColors.lineDark : const Color(0xFFE2E8F0),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        key: ValueKey('group-action-tile-${action.name}'),
        color: surfaceColor,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14),
          onTap: onTap,
          leading: Icon(action.icon, color: AppColors.accent, size: 22),
          title: Text(
            action.label,
            style: TextStyle(
              color: colors.onSurface,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          trailing: Icon(Icons.chevron_right_rounded, color: AppColors.accent),
        ),
      ),
    );
  }
}
