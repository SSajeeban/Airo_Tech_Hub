import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/localization/admin_localizations.dart';
import '../widgets/group_action_panel.dart';
import '../widgets/group_activity_navigation.dart';

class GroupClassScheduleScreen extends ConsumerWidget {
  const GroupClassScheduleScreen({super.key, required this.groupId});

  final String groupId;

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
                GroupActionPanel(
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
                  child: Card(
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
                        backgroundColor: colors.surfaceContainerHighest,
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
                          schedule.isEmpty
                              ? adminUiText(
                                  language,
                                  english: 'No class schedule set.',
                                  tamil: 'வகுப்பு அட்டவணை அமைக்கப்படவில்லை.',
                                  sinhala: 'පන්ති කාලසටහනක් සකසා නැත.',
                                )
                              : schedule,
                          style: TextStyle(color: colors.onSurfaceVariant),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                GroupActivityNavigation(
                  groupId: groupId,
                  currentAction: GroupActivityAction.classSchedule,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
