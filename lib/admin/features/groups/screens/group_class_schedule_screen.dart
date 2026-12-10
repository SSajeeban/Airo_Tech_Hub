import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/localization/admin_localizations.dart';
import '../../../models/group_learning_models.dart';
import '../../../models/app_models.dart';
import '../widgets/group_action_panel.dart';
import '../widgets/group_activity_navigation.dart';

class GroupClassScheduleScreen extends ConsumerWidget {
  const GroupClassScheduleScreen({
    super.key,
    required this.groupId,
    this.embedded = false,
  });

  final String groupId;
  final bool embedded;

  Future<void> _addSchedule(
    BuildContext context,
    WidgetRef ref,
    String language,
    String groupId,
  ) async {
    final scheduledClass = await showDialog<GroupScheduledClass>(
      context: context,
      builder: (_) => _ClassScheduleEditorDialog(
        groupId: groupId,
        language: language,
      ),
    );
    if (scheduledClass == null || !context.mounted) return;

    final updated = [
      scheduledClass,
      ...ref.read(groupScheduledClassesProvider),
    ];
    await _saveSchedules(
      context,
      ref,
      language,
      updated,
      'Class schedule saved.',
      'வகுப்பு அட்டவணை சேமிக்கப்பட்டது.',
      'පන්ති කාලසටහන සුරැකුණි.',
    );
  }

  Future<void> _editSchedule(
    BuildContext context,
    WidgetRef ref,
    String language,
    GroupScheduledClass existing,
  ) async {
    final edited = await showDialog<GroupScheduledClass>(
      context: context,
      builder: (_) => _ClassScheduleEditorDialog(
        groupId: existing.groupId,
        language: language,
        existing: existing,
      ),
    );
    if (edited == null || !context.mounted) return;

    final updated = [
      for (final item in ref.read(groupScheduledClassesProvider))
        if (item.id == existing.id) edited else item,
    ];
    await _saveSchedules(
      context,
      ref,
      language,
      updated,
      'Class schedule updated.',
      'வகுப்பு அட்டவணை புதுப்பிக்கப்பட்டது.',
      'පන්ති කාලසටහන යාවත්කාලීන කරන ලදී.',
    );
  }

  Future<void> _deleteSchedule(
    BuildContext context,
    WidgetRef ref,
    String language,
    GroupScheduledClass scheduledClass,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          adminUiText(
            language,
            english: 'Delete class schedule?',
            tamil: 'வகுப்பு அட்டவணையை நீக்கவா?',
            sinhala: 'පන්ති කාලසටහන මකන්නද?',
          ),
        ),
        content: Text(
          adminUiText(
            language,
            english: 'Delete "${scheduledClass.title}"?',
            tamil: '"${scheduledClass.title}" அட்டவணையை நீக்கவா?',
            sinhala: '"${scheduledClass.title}" කාලසටහන මකන්නද?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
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
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            child: Text(
              adminUiText(
                language,
                english: 'Delete',
                tamil: 'நீக்கு',
                sinhala: 'මකන්න',
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final updated = ref
        .read(groupScheduledClassesProvider)
        .where((item) => item.id != scheduledClass.id)
        .toList();
    await _saveSchedules(
      context,
      ref,
      language,
      updated,
      'Class schedule deleted.',
      'வகுப்பு அட்டவணை நீக்கப்பட்டது.',
      'පන්ති කාලසටහන මකා දමන ලදී.',
    );
  }

  Future<void> _editLegacySchedule(
    BuildContext context,
    WidgetRef ref,
    String language,
    GroupModel group,
  ) async {
    final schedule = await showDialog<String>(
      context: context,
      builder: (_) => _LegacyScheduleEditorDialog(
        schedule: group.schedule,
        language: language,
      ),
    );
    if (schedule == null || !context.mounted) return;
    await _saveLegacySchedule(context, ref, language, group, schedule);
  }

  Future<void> _deleteLegacySchedule(
    BuildContext context,
    WidgetRef ref,
    String language,
    GroupModel group,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          adminUiText(
            language,
            english: 'Delete class schedule?',
            tamil: 'வகுப்பு அட்டவணையை நீக்கவா?',
            sinhala: 'පන්ති කාලසටහන මකන්නද?',
          ),
        ),
        content: Text(
          adminUiText(
            language,
            english: 'Delete "${group.schedule}"?',
            tamil: '"${group.schedule}" அட்டவணையை நீக்கவா?',
            sinhala: '"${group.schedule}" කාලසටහන මකන්නද?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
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
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            child: Text(
              adminUiText(
                language,
                english: 'Delete',
                tamil: 'நீக்கு',
                sinhala: 'මකන්න',
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await _saveLegacySchedule(context, ref, language, group, 'Flexible');
  }

  Future<void> _saveLegacySchedule(
    BuildContext context,
    WidgetRef ref,
    String language,
    GroupModel group,
    String schedule,
  ) async {
    final updatedGroup = GroupModel(
      id: group.id,
      name: group.name,
      code: group.code,
      description: group.description,
      memberCount: group.memberCount,
      schedule: schedule,
      createdAt: group.createdAt,
      customFields: group.customFields,
    );
    try {
      await ref.read(saveGroupProvider)(updatedGroup);
      ref.read(groupsProvider.notifier).update(
        (groups) => [
          for (final item in groups)
            if (item.id == updatedGroup.id) updatedGroup else item,
        ],
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            adminUiText(
              language,
              english: 'Class schedule updated.',
              tamil: 'வகுப்பு அட்டவணை புதுப்பிக்கப்பட்டது.',
              sinhala: 'පන්ති කාලසටහන යාවත්කාලීන කරන ලදී.',
            ),
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            adminUiText(
              language,
              english: 'Could not update class schedule: $error',
              tamil: 'வகுப்பு அட்டவணையைப் புதுப்பிக்க முடியவில்லை: $error',
              sinhala: 'පන්ති කාලසටහන යාවත්කාලීන කළ නොහැකි විය: $error',
            ),
          ),
        ),
      );
    }
  }

  Future<void> _saveSchedules(
    BuildContext context,
    WidgetRef ref,
    String language,
    List<GroupScheduledClass> updated,
    String successEnglish,
    String successTamil,
    String successSinhala,
  ) async {
    try {
      await ref.read(storageServiceProvider).saveGroupClasses(updated);
      ref.read(groupScheduledClassesProvider.notifier).state = updated;
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            adminUiText(
              language,
              english: successEnglish,
              tamil: successTamil,
              sinhala: successSinhala,
            ),
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            adminUiText(
              language,
              english: 'Could not save class schedule: $error',
              tamil: 'வகுப்பு அட்டவணையைச் சேமிக்க முடியவில்லை: $error',
              sinhala: 'පන්ති කාලසටහන සුරැකිය නොහැකි විය: $error',
            ),
          ),
        ),
      );
    }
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

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    final schedule = group.schedule.trim();
    final parsedLegacySchedule = DateTime.tryParse(schedule);
    final hasLegacySchedule =
        schedule.isNotEmpty && schedule.toLowerCase() != 'flexible';
    final legacyScheduleLabel = parsedLegacySchedule == null
        ? schedule
        : DateFormat('EEE, d MMM yyyy · h:mm a').format(parsedLegacySchedule);
    final scheduledClasses =
        ref
            .watch(groupScheduledClassesProvider)
            .where((scheduledClass) => scheduledClass.groupId == groupId)
            .toList()
          ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    final scheduleClassLabel = adminUiText(
      language,
      english: 'Schedule class',
      tamil: 'வகுப்பைத் திட்டமிடு',
      sinhala: 'පන්තිය සැලසුම් කරන්න',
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
              padding: EdgeInsets.all(embedded ? 0 : 20),
              shrinkWrap: embedded,
              physics: embedded
                  ? const NeverScrollableScrollPhysics()
                  : null,
              children: [
                GroupActivityNavigation(
                  groupId: groupId,
                  currentAction: GroupActivityAction.classSchedule,
                  showOtherActions: !embedded,
                  currentContent: GroupActionPanel(
                    icon: Icons.schedule_outlined,
                    label: adminUiText(
                      language,
                      english: 'Class Schedule',
                      tamil: 'வகுப்பு அட்டவணை',
                      sinhala: 'පන්ති කාලසටහන',
                    ),
                    toggleTooltip: adminUiText(
                      language,
                      english: 'Show or hide details',
                      tamil: 'விவரங்களைக் காட்டு அல்லது மறை',
                      sinhala: 'විස්තර පෙන්වන්න හෝ සඟවන්න',
                    ),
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
                                      color: isDark
                                          ? AppColors.headingDark
                                          : AppColors.headingLight,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    group.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: isDark
                                          ? AppColors.mutedDark
                                          : AppColors.mutedLight,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton.filled(
                              key: const ValueKey('class-schedule-add'),
                              tooltip: scheduleClassLabel,
                              onPressed: () => _addSchedule(
                                context,
                                ref,
                                language,
                                groupId,
                              ),
                              icon: const Icon(Icons.add_rounded),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        if (scheduledClasses.isEmpty && !hasLegacySchedule)
                          Card(
                            key: const ValueKey('group-class-schedule-card'),
                            color: isDark
                                ? AppColors.cardDark
                                : AppColors.cardLight,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(
                                color: isDark
                                    ? AppColors.lineDark
                                    : AppColors.lineLight,
                              ),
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
                                      color: isDark
                                          ? AppColors.inkDark
                                          : AppColors.inkLight,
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
                                      color: isDark
                                          ? AppColors.mutedDark
                                          : AppColors.mutedLight,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  FilledButton.icon(
                                    key: const ValueKey(
                                      'class-schedule-empty-add',
                                    ),
                                    onPressed: () => _addSchedule(
                                      context,
                                      ref,
                                      language,
                                      groupId,
                                    ),
                                    icon: const Icon(Icons.add),
                                    label: Text(scheduleClassLabel),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else ...[
                          for (final scheduledClass in scheduledClasses)
                            _ScheduledClassCard(
                              key: ValueKey(
                                'group-class-schedule-${scheduledClass.id}',
                              ),
                              menuId: scheduledClass.id,
                              title: scheduledClass.title,
                              scheduleLabel: DateFormat(
                                'EEE, d MMM yyyy · h:mm a',
                              ).format(scheduledClass.scheduledAt),
                              isDark: isDark,
                              iconBackground: colors.surfaceContainerHighest,
                              language: language,
                              onEdit: () => _editSchedule(
                                context,
                                ref,
                                language,
                                scheduledClass,
                              ),
                              onDelete: () => _deleteSchedule(
                                context,
                                ref,
                                language,
                                scheduledClass,
                              ),
                            ),
                          if (hasLegacySchedule)
                            _ScheduledClassCard(
                              key: const ValueKey(
                                'group-class-schedule-card',
                              ),
                              title: group.name,
                              scheduleLabel: legacyScheduleLabel,
                              isDark: isDark,
                              iconBackground: colors.surfaceContainerHighest,
                              language: language,
                              menuId: 'legacy-$groupId',
                              onEdit: () => _editLegacySchedule(
                                context,
                                ref,
                                language,
                                group,
                              ),
                              onDelete: () => _deleteLegacySchedule(
                                context,
                                ref,
                                language,
                                group,
                              ),
                            ),
                        ],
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

class _ScheduledClassCard extends StatelessWidget {
  const _ScheduledClassCard({
    super.key,
    this.menuId,
    required this.title,
    required this.scheduleLabel,
    required this.isDark,
    required this.iconBackground,
    required this.language,
    this.onEdit,
    this.onDelete,
  });

  final String? menuId;
  final String title;
  final String scheduleLabel;
  final bool isDark;
  final Color iconBackground;
  final String language;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: isDark ? AppColors.cardDark : AppColors.cardLight,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isDark ? AppColors.lineDark : AppColors.lineLight,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 10,
        ),
        leading: CircleAvatar(
          backgroundColor: iconBackground,
          child: const Icon(
            Icons.calendar_month_outlined,
            color: AppColors.accent,
          ),
        ),
        title: Text(
          title,
          style: TextStyle(
            color: isDark ? AppColors.inkDark : AppColors.inkLight,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            scheduleLabel,
            style: TextStyle(
              color: isDark ? AppColors.mutedDark : AppColors.mutedLight,
            ),
          ),
        ),
        trailing: onEdit == null || onDelete == null
            ? null
            : PopupMenuButton<String>(
                key: ValueKey('class-schedule-menu-$menuId'),
                tooltip: adminUiText(
                  language,
                  english: 'More options',
                  tamil: 'மேலும் விருப்பங்கள்',
                  sinhala: 'තවත් විකල්ප',
                ),
                onSelected: (action) {
                  if (action == 'edit') {
                    onEdit!();
                  } else {
                    onDelete!();
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'edit',
                    child: Text(
                      adminUiText(
                        language,
                        english: 'Edit',
                        tamil: 'திருத்து',
                        sinhala: 'සංස්කරණය කරන්න',
                      ),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      adminUiText(
                        language,
                        english: 'Delete',
                        tamil: 'நீக்கு',
                        sinhala: 'මකන්න',
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _ClassScheduleEditorDialog extends StatefulWidget {
  const _ClassScheduleEditorDialog({
    required this.groupId,
    required this.language,
    this.existing,
  });

  final String groupId;
  final String language;
  final GroupScheduledClass? existing;

  @override
  State<_ClassScheduleEditorDialog> createState() =>
      _ClassScheduleEditorDialogState();
}

class _ClassScheduleEditorDialogState
    extends State<_ClassScheduleEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late DateTime _scheduledAt;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _titleController = TextEditingController(text: existing?.title ?? '');
    _scheduledAt = existing?.scheduledAt ?? DateTime.now();
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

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
          english: widget.existing == null
              ? 'Schedule class'
              : 'Edit class schedule',
          tamil: widget.existing == null
              ? 'வகுப்பைத் திட்டமிடு'
              : 'வகுப்பு அட்டவணையைத் திருத்து',
          sinhala: widget.existing == null
              ? 'පන්තිය සැලසුම් කරන්න'
              : 'පන්ති කාලසටහන සංස්කරණය කරන්න',
        ),
      ),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const ValueKey('class-schedule-title'),
              controller: _titleController,
              decoration: InputDecoration(
                labelText: adminUiText(
                  language,
                  english: 'Class title',
                  tamil: 'வகுப்பின் தலைப்பு',
                  sinhala: 'පන්ති මාතෘකාව',
                ),
                border: const OutlineInputBorder(),
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? adminUiText(
                      language,
                      english: 'Enter a class title.',
                      tamil: 'வகுப்பின் தலைப்பை உள்ளிடவும்.',
                      sinhala: 'පන්ති මාතෘකාවක් ඇතුළත් කරන්න.',
                    )
                  : null,
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const ValueKey('class-schedule-date'),
              onPressed: _pickDate,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(
                DateFormat('EEE, d MMM yyyy').format(_scheduledAt),
              ),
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
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              GroupScheduledClass(
                id:
                    widget.existing?.id ??
                    'class_${DateTime.now().microsecondsSinceEpoch}',
                groupId: widget.groupId,
                title: _titleController.text.trim(),
                scheduledAt: _scheduledAt,
              ),
            );
          },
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

class _LegacyScheduleEditorDialog extends StatefulWidget {
  const _LegacyScheduleEditorDialog({
    required this.schedule,
    required this.language,
  });

  final String schedule;
  final String language;

  @override
  State<_LegacyScheduleEditorDialog> createState() =>
      _LegacyScheduleEditorDialogState();
}

class _LegacyScheduleEditorDialogState
    extends State<_LegacyScheduleEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _scheduleController;

  @override
  void initState() {
    super.initState();
    _scheduleController = TextEditingController(text: widget.schedule);
  }

  @override
  void dispose() {
    _scheduleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final language = widget.language;
    return AlertDialog(
      title: Text(
        adminUiText(
          language,
          english: 'Edit class schedule',
          tamil: 'வகுப்பு அட்டவணையைத் திருத்து',
          sinhala: 'පන්ති කාලසටහන සංස්කරණය කරන්න',
        ),
      ),
      content: Form(
        key: _formKey,
        child: TextFormField(
          key: const ValueKey('legacy-class-schedule-value'),
          controller: _scheduleController,
          decoration: InputDecoration(
            labelText: adminUiText(
              language,
              english: 'Class schedule',
              tamil: 'வகுப்பு அட்டவணை',
              sinhala: 'පන්ති කාලසටහන',
            ),
            border: const OutlineInputBorder(),
          ),
          validator: (value) => value == null || value.trim().isEmpty
              ? adminUiText(
                  language,
                  english: 'Enter a class schedule.',
                  tamil: 'வகுப்பு அட்டவணையை உள்ளிடவும்.',
                  sinhala: 'පන්ති කාලසටහනක් ඇතුළත් කරන්න.',
                )
              : null,
        ),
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
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, _scheduleController.text.trim());
          },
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
