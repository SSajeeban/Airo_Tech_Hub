import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/localization/admin_localizations.dart';
import '../../../models/app_models.dart';
import '../widgets/group_action_panel.dart';
import '../widgets/group_activity_navigation.dart';

class GroupClassScheduleScreen extends ConsumerWidget {
  const GroupClassScheduleScreen({super.key, required this.groupId});

  final String groupId;

  Future<void> _editSchedule(
    BuildContext context,
    WidgetRef ref,
    GroupModel group,
    String language,
  ) async {
    final initial = DateTime.tryParse(group.schedule) ?? DateTime.now();
    final scheduledAt = await showDialog<DateTime>(
      context: context,
      builder: (_) => _ClassScheduleEditorDialog(
        initial: initial,
        language: language,
        isEditing: group.schedule.trim().isNotEmpty,
      ),
    );
    if (scheduledAt == null || !context.mounted) return;

    ref.read(groupsProvider.notifier).update(
      (groups) => [
        for (final item in groups)
          if (item.id == group.id)
            GroupModel(
              id: item.id,
              name: item.name,
              code: item.code,
              description: item.description,
              memberCount: item.memberCount,
              schedule: scheduledAt.toIso8601String(),
              createdAt: item.createdAt,
              customFields: item.customFields,
            )
          else
            item,
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final language = ref.watch(languageProvider);
    final group = ref
        .watch(groupsProvider)
        .where((item) => item.id == groupId)
        .firstOrNull;

    if (group == null) {
      return Center(
        child: TextButton(
          onPressed: () => context.go('/app/groups'),
          child: Text(
            adminUiText(
              language,
              english: 'Group not found. Back to groups',
              tamil: 'குழு கிடைக்கவில்லை. குழுக்களுக்குத் திரும்பு',
              sinhala: 'කණ්ඩායම හමු නොවීය. කණ්ඩායම් වෙත ආපසු',
            ),
          ),
        ),
      );
    }

    final colors = Theme.of(context).colorScheme;
    final schedule = group.schedule.trim();
    final parsedSchedule = DateTime.tryParse(schedule);
    final scheduleLabel = parsedSchedule == null
        ? schedule
        : DateFormat('EEE, d MMM yyyy · h:mm a').format(parsedSchedule);
    void scheduleAction() {
      _editSchedule(context, ref, group, language);
    }
    final scheduleActionLabel = adminUiText(
      language,
      english: schedule.isEmpty ? 'Schedule class' : 'Edit schedule',
      tamil: schedule.isEmpty
          ? 'வகுப்பைத் திட்டமிடு'
          : 'அட்டவணையைத் திருத்து',
      sinhala: schedule.isEmpty
          ? 'පන්තිය සැලසුම් කරන්න'
          : 'කාලසටහන සංස්කරණය කරන්න',
    );

    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                GroupActivityNavigation(
                  groupId: groupId,
                  currentAction: GroupActivityAction.classSchedule,
                  currentContent: GroupActionPanel(
                    icon: Icons.schedule_outlined,
                    label: adminUiText(
                      language,
                      english: 'Class Schedule',
                      tamil: 'வகுப்பு அட்டவணை',
                      sinhala: 'පන්ති කාලසටහන',
                    ),
                    closeTooltip: adminUiText(
                      language,
                      english: 'Back to group actions',
                      tamil: 'குழு செயல்களுக்குத் திரும்பு',
                      sinhala: 'කණ්ඩායම් ක්‍රියා වෙත ආපසු',
                    ),
                    onClose: () => context.pop(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    adminUiText(
                                      language,
                                      english: 'Class schedule management',
                                      tamil: 'வகுப்பு அட்டவணை மேலாண்மை',
                                      sinhala: 'පන්ති කාලසටහන් කළමනාකරණය',
                                    ),
                                    style: TextStyle(
                                      color: colors.onSurface,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    group.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton.filled(
                              key: const ValueKey('class-schedule-add'),
                              tooltip: scheduleActionLabel,
                              onPressed: scheduleAction,
                              icon: Icon(
                                schedule.isEmpty
                                    ? Icons.add_rounded
                                    : Icons.edit_outlined,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        if (schedule.isEmpty)
                          Card(
                            key: const ValueKey('group-class-schedule-card'),
                            color: colors.surface,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(color: colors.outlineVariant),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                children: [
                                  const Icon(
                                    Icons.event_available_outlined,
                                    size: 42,
                                    color: AppColors.accent,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    adminUiText(
                                      language,
                                      english: 'No classes scheduled yet',
                                      tamil: 'வகுப்புகள் இன்னும் திட்டமிடப்படவில்லை',
                                      sinhala: 'තවම පන්ති සැලසුම් කර නැත',
                                    ),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: colors.onSurface,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    adminUiText(
                                      language,
                                      english:
                                          'Choose a date and time for this group.',
                                      tamil:
                                          'இந்தக் குழுவிற்கான தேதியையும் நேரத்தையும் தேர்ந்தெடுக்கவும்.',
                                      sinhala:
                                          'මෙම කණ්ඩායම සඳහා දිනයක් සහ වේලාවක් තෝරන්න.',
                                    ),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  FilledButton.icon(
                                    key: const ValueKey('class-schedule-edit'),
                                    onPressed: scheduleAction,
                                    icon: const Icon(Icons.add),
                                    label: Text(scheduleActionLabel),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else
                          Card(
                            key: const ValueKey('group-class-schedule-card'),
                            color: colors.surface,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(color: colors.outlineVariant),
                            ),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 10,
                              ),
                              leading: CircleAvatar(
                                backgroundColor:
                                    colors.surfaceContainerHighest,
                                child: const Icon(
                                  Icons.calendar_month_outlined,
                                  color: AppColors.accent,
                                ),
                              ),
                              title: Text(
                                group.name,
                                style: TextStyle(
                                  color: colors.onSurface,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  scheduleLabel,
                                  style: TextStyle(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              trailing: IconButton(
                                key: const ValueKey('class-schedule-edit'),
                                tooltip: scheduleActionLabel,
                                onPressed: scheduleAction,
                                icon: const Icon(Icons.edit_outlined),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ClassScheduleEditorDialog extends StatefulWidget {
  const _ClassScheduleEditorDialog({
    required this.initial,
    required this.language,
    required this.isEditing,
  });

  final DateTime initial;
  final String language;
  final bool isEditing;

  @override
  State<_ClassScheduleEditorDialog> createState() =>
      _ClassScheduleEditorDialogState();
}

class _ClassScheduleEditorDialogState
    extends State<_ClassScheduleEditorDialog> {
  late DateTime _scheduledAt = widget.initial;

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _scheduledAt,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;
    setState(
      () => _scheduledAt = DateTime(
        date.year,
        date.month,
        date.day,
        _scheduledAt.hour,
        _scheduledAt.minute,
      ),
    );
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_scheduledAt),
    );
    if (time == null || !mounted) return;
    setState(
      () => _scheduledAt = DateTime(
        _scheduledAt.year,
        _scheduledAt.month,
        _scheduledAt.day,
        time.hour,
        time.minute,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final language = widget.language;
    return AlertDialog(
      title: Text(
        adminUiText(
          language,
          english: widget.isEditing ? 'Edit class schedule' : 'Schedule class',
          tamil: widget.isEditing
              ? 'வகுப்பு அட்டவணையைத் திருத்து'
              : 'வகுப்பைத் திட்டமிடு',
          sinhala: widget.isEditing
              ? 'පන්ති කාලසටහන සංස්කරණය කරන්න'
              : 'පන්තිය සැලසුම් කරන්න',
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OutlinedButton.icon(
            key: const ValueKey('class-schedule-date'),
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_today_outlined),
            label: Text(DateFormat('EEE, d MMM yyyy').format(_scheduledAt)),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const ValueKey('class-schedule-time'),
            onPressed: _pickTime,
            icon: const Icon(Icons.schedule_outlined),
            label: Text(
              TimeOfDay.fromDateTime(_scheduledAt).format(context),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            adminUiText(
              language,
              english: 'Cancel',
              tamil: 'ரத்து',
              sinhala: 'අවලංගු කරන්න',
            ),
          ),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _scheduledAt),
          child: Text(
            adminUiText(
              language,
              english: 'Save',
              tamil: 'சேமி',
              sinhala: 'සුරකින්න',
            ),
          ),
        ),
      ],
    );
  }
}
