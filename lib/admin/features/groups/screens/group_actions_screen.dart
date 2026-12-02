import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/localization/admin_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../models/app_models.dart';
import '../widgets/group_activity_navigation.dart';

class GroupActionsScreen extends ConsumerWidget {
  const GroupActionsScreen({super.key, required this.groupId});

  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final group = ref
        .watch(groupsProvider)
        .where((group) => group.id == groupId)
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
    final title = adminUiText(
      language,
      english: 'Activities',
      tamil: 'செயல்பாடுகள்',
      sinhala: 'ක්‍රියාකාරකම්',
    );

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
                    Text(
                      title,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            color: Theme.of(context).colorScheme.onSurface,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const SizedBox(height: 20),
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
                      _GroupActivityExpansion(
                        group: group,
                        action: action,
                        language: language,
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

class _GroupActivityExpansion extends ConsumerWidget {
  const _GroupActivityExpansion({
    required this.group,
    required this.action,
    required this.language,
  });

  final GroupModel group;
  final GroupActivityAction action;
  final String language;

  String _text(String english, String tamil, String sinhala) =>
      adminUiText(language, english: english, tamil: tamil, sinhala: sinhala);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
      child: ExpansionTile(
        key: PageStorageKey<String>('${group.id}-${action.name}'),
        backgroundColor: surfaceColor,
        collapsedBackgroundColor: surfaceColor,
        shape: shape,
        collapsedShape: shape,
        tilePadding: const EdgeInsets.symmetric(horizontal: 14),
        childrenPadding: EdgeInsets.zero,
        iconColor: AppColors.accent,
        collapsedIconColor: AppColors.accent,
        leading: Icon(_icon, color: AppColors.accent, size: 22),
        title: Text(
          action.label,
          style: TextStyle(
            color: colors.onSurface,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
        children: [_content(context, ref, colors)],
      ),
    );
  }

  IconData get _icon => switch (action) {
    GroupActivityAction.uploadFile => Icons.folder_outlined,
    GroupActivityAction.addMembers => Icons.group_add_outlined,
    GroupActivityAction.createQuiz => Icons.quiz_outlined,
    GroupActivityAction.scheduleMeeting => Icons.video_call_outlined,
    GroupActivityAction.classSchedule => Icons.schedule_outlined,
  };

  Widget _content(BuildContext context, WidgetRef ref, ColorScheme colors) {
    final children = switch (action) {
      GroupActivityAction.uploadFile => _filePreview(ref, colors),
      GroupActivityAction.addMembers => _memberPreview(ref, colors),
      GroupActivityAction.createQuiz => _quizPreview(ref, colors),
      GroupActivityAction.scheduleMeeting => _meetingPreview(ref, colors),
      GroupActivityAction.classSchedule => [
        Text(
          group.schedule.trim().isEmpty
              ? _text(
                  'No class schedule set.',
                  'வகுப்பு அட்டவணை அமைக்கப்படவில்லை.',
                  'පන්ති කාලසටහනක් සකසා නැත.',
                )
              : group.schedule,
          style: TextStyle(color: colors.onSurfaceVariant),
        ),
      ],
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...children,
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => openGroupActivity(context, group.id, action),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: Text(_managementLabel),
            ),
          ),
        ],
      ),
    );
  }

  String get _managementLabel => switch (action) {
    GroupActivityAction.uploadFile => _text(
      'Open file manager',
      'கோப்பு மேலாளரைத் திற',
      'ගොනු කළමනාකරු විවෘත කරන්න',
    ),
    GroupActivityAction.addMembers => _text(
      'Manage members',
      'உறுப்பினர்களை நிர்வகி',
      'සාමාජිකයින් කළමනාකරණය කරන්න',
    ),
    GroupActivityAction.createQuiz => _text(
      'Manage quizzes',
      'வினாடி வினாக்களை நிர்வகி',
      'ප්‍රශ්නාවලි කළමනාකරණය කරන්න',
    ),
    GroupActivityAction.scheduleMeeting => _text(
      'Manage meetings',
      'கூட்டங்களை நிர்வகி',
      'රැස්වීම් කළමනාකරණය කරන්න',
    ),
    GroupActivityAction.classSchedule => _text(
      'Open class schedule',
      'வகுப்பு அட்டவணையைத் திற',
      'පන්ති කාලසටහන විවෘත කරන්න',
    ),
  };

  List<Widget> _filePreview(WidgetRef ref, ColorScheme colors) {
    final files = ref.watch(libraryItemsProvider).take(3).toList();
    if (files.isEmpty) {
      return [
        _emptyMessage(
          _text(
            'No files uploaded yet.',
            'கோப்புகள் இன்னும் பதிவேற்றப்படவில்லை.',
            'තවම ගොනු උඩුගත කර නැත.',
          ),
          colors,
        ),
      ];
    }

    return [
      for (final file in files)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            Icons.insert_drive_file_outlined,
            color: colors.primary,
          ),
          title: Text(file.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text('${file.folder} · ${file.size}'),
        ),
    ];
  }

  List<Widget> _memberPreview(WidgetRef ref, ColorScheme colors) {
    final members = ref
        .watch(membersProvider)
        .where((member) {
          return member.groupIds.contains(group.id) ||
              member.groupId == group.id ||
              (member.groupId == null && member.groupName == group.name);
        })
        .take(3)
        .toList();
    if (members.isEmpty) {
      return [
        _emptyMessage(
          _text(
            'No members in this group yet.',
            'இந்தக் குழுவில் இன்னும் உறுப்பினர்கள் இல்லை.',
            'මෙම කණ්ඩායමේ තවම සාමාජිකයින් නැත.',
          ),
          colors,
        ),
      ];
    }

    return [
      for (final member in members)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CircleAvatar(
            backgroundColor: colors.surfaceContainerHighest,
            child: Text(member.initial),
          ),
          title: Text(member.name),
          subtitle: Text(member.status),
        ),
    ];
  }

  List<Widget> _quizPreview(WidgetRef ref, ColorScheme colors) {
    final quizzes = ref
        .watch(groupQuizzesProvider)
        .where((quiz) => quiz.groupId == group.id)
        .take(3)
        .toList();
    if (quizzes.isEmpty) {
      return [
        _emptyMessage(
          _text(
            'No quizzes yet.',
            'இன்னும் வினாடி வினாக்கள் இல்லை.',
            'තවම ප්‍රශ්නාවලි නැත.',
          ),
          colors,
        ),
      ];
    }

    return [
      for (final quiz in quizzes)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.quiz_outlined, color: colors.primary),
          title: Text(quiz.title),
          subtitle: Text(
            _text(
              '${quiz.questions.length} questions',
              '${quiz.questions.length} கேள்விகள்',
              '${quiz.questions.length} ප්‍රශ්න',
            ),
          ),
        ),
    ];
  }

  List<Widget> _meetingPreview(WidgetRef ref, ColorScheme colors) {
    final meetings =
        ref
            .watch(groupScheduledMeetingsProvider)
            .where((meeting) => meeting.groupId == group.id)
            .toList()
          ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    if (meetings.isEmpty) {
      return [
        _emptyMessage(
          _text(
            'No scheduled meetings.',
            'திட்டமிடப்பட்ட கூட்டங்கள் இல்லை.',
            'සැලසුම් කළ රැස්වීම් නැත.',
          ),
          colors,
        ),
      ];
    }

    return [
      for (final meeting in meetings.take(3))
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.event_outlined, color: colors.primary),
          title: Text(meeting.title),
          subtitle: Text(
            DateFormat('EEE, d MMM yyyy · h:mm a').format(meeting.scheduledAt),
          ),
        ),
    ];
  }

  Widget _emptyMessage(String message, ColorScheme colors) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Text(message, style: TextStyle(color: colors.onSurfaceVariant)),
  );
}
