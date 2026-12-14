import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_icons.dart';
import '../../../core/providers/app_providers.dart';
import '../../../models/app_models.dart';

enum _CalendarView { weekly, monthly, yearly }

enum _GroupCardAction { edit, delete }

String _groupCustomField(GroupModel? group, String name) {
  if (group == null) return '';
  for (final entry in group.customFields.entries) {
    if (entry.key.trim().toLowerCase() == name.toLowerCase() &&
        entry.value.trim().isNotEmpty) {
      return entry.value.trim();
    }
  }
  return '';
}

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  _CalendarView _calendarView = _CalendarView.weekly;
  DateTime _currentDate = DateTime.now();
  DateTime _selectedDate = DateTime.now();
  DateTime _meetingClock = DateTime.now();
  Timer? _meetingExpiryTimer;
  DateTime? _scheduledMeetingExpiry;

  @override
  void dispose() {
    _meetingExpiryTimer?.cancel();
    super.dispose();
  }

  void _scheduleMeetingExpiry(DateTime? expiry, DateTime now) {
    if (_scheduledMeetingExpiry == expiry &&
        (_meetingExpiryTimer?.isActive ?? false)) {
      return;
    }

    _meetingExpiryTimer?.cancel();
    _scheduledMeetingExpiry = expiry;
    if (expiry == null) return;

    final delay = expiry.difference(now) + const Duration(milliseconds: 10);
    _meetingExpiryTimer = Timer(delay, () {
      _scheduledMeetingExpiry = null;
      if (!mounted) return;
      if (expiry.isAfter(_meetingClock)) _meetingClock = expiry;
      setState(() {});
    });
  }

  DateTime _startOfWeek(DateTime date) {
    return DateTime(date.year, date.month, date.day - date.weekday % 7);
  }

  void _onToday() {
    setState(() {
      _currentDate = DateTime.now();
      _selectedDate = DateTime.now();
    });
  }

  void _movePeriod(int direction) {
    setState(() {
      switch (_calendarView) {
        case _CalendarView.weekly:
          _currentDate = _currentDate.add(Duration(days: direction * 7));
        case _CalendarView.monthly:
          _currentDate = DateTime(
            _currentDate.year,
            _currentDate.month + direction,
          );
        case _CalendarView.yearly:
          _currentDate = DateTime(
            _currentDate.year + direction,
            _currentDate.month,
          );
      }
      _selectedDate = _currentDate;
    });
  }

  String _periodTitle(bool isTamil, bool isSinhala) {
    switch (_calendarView) {
      case _CalendarView.weekly:
        final start = _startOfWeek(_currentDate);
        final end = start.add(const Duration(days: 6));
        if (isTamil) {
          const taMonths = [
            'ஜன',
            'பிப்',
            'மார்',
            'ஏப்',
            'மே',
            'ஜூன்',
            'ஜூலை',
            'ஆக',
            'செப்',
            'அக்',
            'நவ',
            'டிச',
          ];
          return '${start.day} ${taMonths[start.month - 1]} – ${end.day} ${taMonths[end.month - 1]} ${end.year}';
        }
        if (isSinhala) {
          const siMonths = [
            'ජන',
            'පෙබ',
            'මාර්',
            'අප්‍රේ',
            'මැයි',
            'ජූනි',
            'ජූලි',
            'අගෝ',
            'සැප්',
            'ඔක්',
            'නොවැ',
            'දෙසැ',
          ];
          return '${start.day} ${siMonths[start.month - 1]} – ${end.day} ${siMonths[end.month - 1]} ${end.year}';
        }
        final f = DateFormat('d MMM');
        return '${f.format(start)} – ${f.format(end)} ${_currentDate.year}';
      case _CalendarView.monthly:
        if (isTamil) {
          const taFullMonths = [
            'ஜனவரி',
            'பிப்ரவரி',
            'மார்ச்',
            'ஏப்ரல்',
            'மே',
            'ஜூன்',
            'ஜூலை',
            'ஆகஸ்ட்',
            'செப்டம்பர்',
            'அக்டோபர்',
            'நவம்பர்',
            'டிசம்பர்',
          ];
          return '${taFullMonths[_currentDate.month - 1]} ${_currentDate.year}';
        }
        if (isSinhala) {
          const siFullMonths = [
            'ජනවාරි',
            'පෙබරවාරි',
            'මාර්තු',
            'අප්‍රේල්',
            'මැයි',
            'ජූනි',
            'ජූලි',
            'අගෝස්තු',
            'සැප්තැම්බර්',
            'ඔක්තෝබර්',
            'නොවැම්බර්',
            'දෙසැම්බර්',
          ];
          return '${siFullMonths[_currentDate.month - 1]} ${_currentDate.year}';
        }
        return DateFormat('MMMM yyyy').format(_currentDate);
      case _CalendarView.yearly:
        return '${_currentDate.year}';
    }
  }

  void _selectDate(DateTime date) {
    setState(() {
      _selectedDate = date;
      _currentDate = date;
    });
  }

  Future<void> _showCreateGroupSheet() async {
    final themeMode = ref.read(themeModeProvider);
    final isDark =
        themeMode == ThemeMode.dark ||
        (themeMode == ThemeMode.system &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark);
    final details = await showModalBottomSheet<_NewGroupDetails>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: isDark ? AppColors.cardDark : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _CreateGroupSheet(isDark: isDark),
    );
    if (details == null || !mounted) return;

    final now = DateTime.now();
    final normalizedCode = details.name
        .replaceAll(RegExp(r'[^A-Za-z0-9]'), '')
        .toUpperCase();
    final group = GroupModel(
      id: 'grp_${now.microsecondsSinceEpoch}',
      name: details.name,
      code: normalizedCode.isEmpty
          ? 'AIR01'
          : normalizedCode.substring(0, normalizedCode.length.clamp(0, 6)),
      description: details.description,
      memberCount: 0,
      schedule: 'Flexible',
      createdAt: now,
      customFields: details.grade.isEmpty ? {} : {'Grade': details.grade},
    );
    ref.read(groupsProvider.notifier).update((groups) => [...groups, group]);
  }

  Future<void> _deleteGroup(GroupModel group, String language) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          language == 'ta'
              ? 'குழுவை நீக்கவா?'
              : language == 'si'
              ? 'කණ්ඩායම මකා දමන්නද?'
              : 'Delete group?',
        ),
        content: Text(
          language == 'ta'
              ? '"${group.name}" குழுவை நீக்க விரும்புகிறீர்களா?'
              : language == 'si'
              ? '"${group.name}" කණ්ඩායම මකා දැමීමට ඔබට විශ්වාසද?'
              : 'Are you sure you want to delete "${group.name}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              language == 'ta'
                  ? 'ரத்து'
                  : language == 'si'
                  ? 'අවලංගු කරන්න'
                  : 'Cancel',
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            child: Text(
              language == 'ta'
                  ? 'நீக்கு'
                  : language == 'si'
                  ? 'මකන්න'
                  : 'Delete',
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    ref
        .read(groupsProvider.notifier)
        .update(
          (groups) => groups.where((item) => item.id != group.id).toList(),
        );
  }

  @override
  Widget build(BuildContext context) {
    final groups = ref.watch(groupsProvider);
    final members = ref.watch(membersProvider);
    final meetings = ref.watch(meetingsProvider);
    final notices = ref.watch(noticesProvider);
    final language = ref.watch(languageProvider);
    final isTamil = language == 'ta';
    final isSinhala = language == 'si';
    final themeMode = ref.watch(themeModeProvider);
    final isDark =
        themeMode == ThemeMode.dark ||
        (themeMode == ThemeMode.system &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark);
    final actualNow = DateTime.now();
    if (actualNow.isAfter(_meetingClock)) _meetingClock = actualNow;
    final now = _meetingClock;
    final meetingsForSelectedDate =
        meetings
            .where(
              (meeting) =>
                  DateUtils.isSameDay(meeting.scheduledTime, _selectedDate),
            )
            .where(
              (meeting) =>
                  !DateUtils.isSameDay(_selectedDate, now) ||
                  meeting.scheduledTime
                      .add(Duration(minutes: meeting.durationMinutes))
                      .isAfter(now),
            )
            .toList()
          ..sort((a, b) => a.scheduledTime.compareTo(b.scheduledTime));
    final nextMeetingExpiry = DateUtils.isSameDay(_selectedDate, now)
        ? meetingsForSelectedDate
              .map(
                (meeting) => meeting.scheduledTime.add(
                  Duration(minutes: meeting.durationMinutes),
                ),
              )
              .where((expiry) => expiry.isAfter(now))
              .fold<DateTime?>(null, (earliest, expiry) {
                if (earliest == null || expiry.isBefore(earliest)) {
                  return expiry;
                }
                return earliest;
              })
        : null;
    _scheduleMeetingExpiry(nextMeetingExpiry, now);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 720;
        final wide = constraints.maxWidth >= 1100;
        final padding = compact ? 16.0 : 26.0;
        final calendar = _CalendarCard(
          view: _calendarView,
          currentDate: _currentDate,
          selectedDate: _selectedDate,
          title: _periodTitle(isTamil, isSinhala),
          meetings: meetings,
          isTamil: isTamil,
          isSinhala: isSinhala,
          isDark: isDark,
          onViewChanged: (view) => setState(() {
            _calendarView = view;
          }),
          onMovePeriod: _movePeriod,
          onSelectDate: _selectDate,
          onToday: _onToday,
        );
        final eventPanel = _EventCard(
          meetings: meetingsForSelectedDate,
          groups: groups,
          selectedDate: _selectedDate,
          isTamil: isTamil,
          isSinhala: isSinhala,
          isDark: isDark,
        );

        return ListView(
          padding: EdgeInsets.fromLTRB(padding, 18, padding, 28),
          children: [
            _NoticeBoard(
              notices: notices,
              isTamil: isTamil,
              isSinhala: isSinhala,
              isDark: isDark,
            ),
            const SizedBox(height: 18),
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 4, child: calendar),
                  const SizedBox(width: 16),
                  SizedBox(width: 300, child: eventPanel),
                ],
              )
            else ...[
              calendar,
              const SizedBox(height: 14),
              eventPanel,
            ],
            const SizedBox(height: 18),
            _GroupCards(
              groups: groups,
              members: members,
              isTamil: isTamil,
              isSinhala: isSinhala,
              onGroupSelected: (group) =>
                  context.push('/app/groups/${group.id}'),
              onAddGroup: _showCreateGroupSheet,
              onEditGroup: (group) =>
                  context.push('/app/groups/edit', extra: group),
              onDeleteGroup: (group) {
                _deleteGroup(group, language);
              },
            ),
          ],
        );
      },
    );
  }
}

class _NoticeBoard extends StatelessWidget {
  const _NoticeBoard({
    required this.notices,
    required this.isTamil,
    required this.isSinhala,
    required this.isDark,
  });

  final List<NoticeModel> notices;
  final bool isTamil;
  final bool isSinhala;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final latest = [...notices]
      ..sort((left, right) => right.publishedAt.compareTo(left.publishedAt));
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('dashboard-notice-card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? AppColors.lineDark : AppColors.lineLight,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isTamil
                ? 'அறிவிப்பு பலகை'
                : isSinhala
                ? 'දැනුම් පුවරුව'
                : 'Notice board',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 6),
          if (latest.isEmpty)
            Text(
              isTamil
                  ? 'அறிவிப்புகள் எதுவும் இல்லை.'
                  : isSinhala
                  ? 'තවම දැනුම්දීම් නැත.'
                  : 'No notices yet.',
              style: TextStyle(color: colors.onSurfaceVariant),
            )
          else
            ...latest
                .take(2)
                .map(
                  (notice) => Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Row(
                      children: [
                        if (notice.isPinned)
                          Padding(
                            padding: EdgeInsets.only(right: 6),
                            child: Icon(
                              Icons.push_pin,
                              size: 14,
                              color: isDark ? Colors.white : null,
                            ),
                          ),
                        Expanded(
                          child: Text(
                            isTamil
                                ? (notice.titleTa.isNotEmpty
                                      ? notice.titleTa
                                      : notice.title)
                                : isSinhala
                                ? (notice.titleSi.isNotEmpty
                                      ? notice.titleSi
                                      : notice.title)
                                : notice.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: colors.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ],
      ),
    );
  }
}

class _CalendarCard extends StatelessWidget {
  const _CalendarCard({
    required this.view,
    required this.currentDate,
    required this.selectedDate,
    required this.title,
    required this.meetings,
    required this.isTamil,
    required this.isSinhala,
    required this.isDark,
    required this.onViewChanged,
    required this.onMovePeriod,
    required this.onSelectDate,
    required this.onToday,
  });

  final _CalendarView view;
  final DateTime currentDate;
  final DateTime selectedDate;
  final String title;
  final List<MeetingModel> meetings;
  final bool isTamil;
  final bool isSinhala;
  final bool isDark;
  final ValueChanged<_CalendarView> onViewChanged;
  final ValueChanged<int> onMovePeriod;
  final ValueChanged<DateTime> onSelectDate;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    const navy = Color(0xFF1F2A5A);
    const teal = Color(0xFF1B9A85);
    final compact = MediaQuery.sizeOf(context).width < 400;
    final colors = Theme.of(context).colorScheme.copyWith(
      brightness: isDark ? Brightness.dark : Brightness.light,
      surface: isDark ? AppColors.cardDark : AppColors.cardLight,
      surfaceContainerHighest: isDark
          ? AppColors.surfaceDark
          : AppColors.surfaceLight,
      onSurface: isDark ? AppColors.inkDark : AppColors.inkLight,
      onSurfaceVariant: isDark ? AppColors.mutedDark : AppColors.mutedLight,
      outlineVariant: isDark ? AppColors.lineDark : AppColors.lineLight,
    );
    final selectedColor = isDark ? teal : navy;
    final periodControls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildNavIconButton(
          Icons.chevron_left,
          () => onMovePeriod(-1),
          colors.onSurface,
          colors.outlineVariant,
          compact: compact,
        ),
        SizedBox(width: compact ? 4 : 6),
        OutlinedButton(
          onPressed: onToday,
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            minimumSize: Size.zero,
            side: BorderSide(color: colors.outlineVariant),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          child: Text(
            isTamil
                ? 'இன்று'
                : isSinhala
                ? 'අද'
                : 'Today',
            style: TextStyle(
              color: colors.onSurface,
              fontWeight: FontWeight.w600,
              fontSize: compact ? 11 : 15,
            ),
          ),
        ),
        SizedBox(width: compact ? 4 : 6),
        _buildNavIconButton(
          Icons.chevron_right,
          () => onMovePeriod(1),
          colors.onSurface,
          colors.outlineVariant,
          compact: compact,
        ),
      ],
    );
    final viewSwitches = Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      padding: const EdgeInsets.all(3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildViewButton(
            context,
            _CalendarView.weekly,
            isTamil
                ? 'வாராந்திர'
                : isSinhala
                ? 'සතිපතා'
                : 'Weekly',
            teal,
            colors.onSurface,
          ),
          _buildViewButton(
            context,
            _CalendarView.monthly,
            isTamil
                ? 'மாதாந்திர'
                : isSinhala
                ? 'මාසික'
                : 'Monthly',
            teal,
            colors.onSurface,
          ),
          _buildViewButton(
            context,
            _CalendarView.yearly,
            isTamil
                ? 'வருடாந்திர'
                : isSinhala
                ? 'වාර්ෂික'
                : 'Yearly',
            teal,
            colors.onSurface,
          ),
        ],
      ),
    );

    return Container(
      key: const ValueKey('dashboard-calendar-card'),
      padding: EdgeInsets.all(compact ? 9 : 20),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Date range (e.g. "15 Nov – 21 Nov 2026")
          InkWell(
            onTap: () async {
              final date = await showDatePicker(
                context: context,
                initialDate: selectedDate,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (date != null) onSelectDate(date);
            },
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: colors.onSurface,
                ),
              ),
            ),
          ),
          SizedBox(height: compact ? 6 : 16),

          // View switches + Nav buttons
          if (compact)
            Row(
              children: [
                periodControls,
                const Spacer(),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: viewSwitches,
                  ),
                ),
              ],
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                FittedBox(fit: BoxFit.scaleDown, child: viewSwitches),
                periodControls,
              ],
            ),
          SizedBox(height: compact ? 8 : 20),

          // Day Views
          switch (view) {
            _CalendarView.weekly => _WeekView(
              currentDate: currentDate,
              selectedDate: selectedDate,
              meetings: meetings,
              isTamil: isTamil,
              isSinhala: isSinhala,
              colors: colors,
              onSelectDate: onSelectDate,
              selectedColor: selectedColor,
              tealColor: teal,
            ),
            _CalendarView.monthly => _MonthView(
              currentDate: currentDate,
              selectedDate: selectedDate,
              meetings: meetings,
              isTamil: isTamil,
              isSinhala: isSinhala,
              colors: colors,
              onSelectDate: onSelectDate,
              selectedColor: selectedColor,
              tealColor: teal,
            ),
            _CalendarView.yearly => _YearView(
              currentDate: currentDate,
              meetings: meetings,
              isTamil: isTamil,
              isSinhala: isSinhala,
              colors: colors,
              selectedColor: selectedColor,
              tealColor: teal,
              onSelectMonth: (month) {
                onViewChanged(_CalendarView.monthly);
                onSelectDate(DateTime(currentDate.year, month));
              },
            ),
          },
        ],
      ),
    );
  }

  Widget _buildViewButton(
    BuildContext context,
    _CalendarView targetView,
    String label,
    Color activeColor,
    Color textColor,
  ) {
    final isSelected = view == targetView;
    final compact = MediaQuery.sizeOf(context).width < 400;
    return InkWell(
      onTap: () => onViewChanged(targetView),
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 4 : 14,
          vertical: compact ? 5 : 8,
        ),
        decoration: BoxDecoration(
          color: isSelected ? activeColor : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : textColor,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            fontSize: compact ? 10 : 15,
          ),
        ),
      ),
    );
  }

  Widget _buildNavIconButton(
    IconData icon,
    VoidCallback onPressed,
    Color iconColor,
    Color borderColor, {
    required bool compact,
  }) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        constraints: BoxConstraints(
          minWidth: compact ? 28 : 48,
          minHeight: compact ? 28 : 48,
        ),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border.all(color: borderColor),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, size: compact ? 16 : 18, color: iconColor),
      ),
    );
  }
}

class _WeekView extends StatelessWidget {
  const _WeekView({
    required this.currentDate,
    required this.selectedDate,
    required this.meetings,
    required this.isTamil,
    required this.isSinhala,
    required this.colors,
    required this.onSelectDate,
    required this.selectedColor,
    required this.tealColor,
  });

  final DateTime currentDate;
  final DateTime selectedDate;
  final List<MeetingModel> meetings;
  final bool isTamil;
  final bool isSinhala;
  final ColorScheme colors;
  final ValueChanged<DateTime> onSelectDate;
  final Color selectedColor;
  final Color tealColor;

  @override
  Widget build(BuildContext context) {
    final startOfWeek = DateTime(
      currentDate.year,
      currentDate.month,
      currentDate.day - currentDate.weekday % 7,
    );
    final days = List.generate(7, (i) => startOfWeek.add(Duration(days: i)));

    return Row(
      children: [
        for (int i = 0; i < days.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: _DayColumn(
              date: days[i],
              isSelected: DateUtils.isSameDay(days[i], selectedDate),
              isToday: DateUtils.isSameDay(days[i], DateTime.now()),
              meetingCount: meetings
                  .where((m) => DateUtils.isSameDay(m.scheduledTime, days[i]))
                  .length,
              isTamil: isTamil,
              isSinhala: isSinhala,
              selectedColor: selectedColor,
              tealColor: tealColor,
              textColor: colors.onSurface,
              mutedColor: colors.onSurfaceVariant,
              surfaceColor: colors.surface,
              outlineColor: colors.outlineVariant,
              onTap: () => onSelectDate(days[i]),
            ),
          ),
        ],
      ],
    );
  }
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({
    required this.date,
    required this.isSelected,
    required this.isToday,
    required this.meetingCount,
    required this.isTamil,
    required this.isSinhala,
    required this.selectedColor,
    required this.tealColor,
    required this.textColor,
    required this.mutedColor,
    required this.surfaceColor,
    required this.outlineColor,
    required this.onTap,
  });

  final DateTime date;
  final bool isSelected;
  final bool isToday;
  final int meetingCount;
  final bool isTamil;
  final bool isSinhala;
  final Color selectedColor;
  final Color tealColor;
  final Color textColor;
  final Color mutedColor;
  final Color surfaceColor;
  final Color outlineColor;
  final VoidCallback onTap;

  static const _taDayNames = [
    'திங்',
    'செவ்',
    'புதன்',
    'வியா',
    'வெள்',
    'சனி',
    'ஞாயி',
  ];
  static const _siDayNames = [
    'සඳු',
    'අඟ',
    'බදා',
    'බ්‍රහ',
    'සිකු',
    'සෙන',
    'ඉරි',
  ];

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 400;
    final hasEvents = meetingCount > 0;
    final dayLabel = isTamil
        ? _taDayNames[date.weekday - 1]
        : isSinhala
        ? _siDayNames[date.weekday - 1]
        : DateFormat('EEE').format(date);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: compact ? 13 : 16,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              dayLabel,
              style: TextStyle(
                color: isSelected ? selectedColor : mutedColor,
                fontSize: compact ? 10 : 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
        SizedBox(height: compact ? 2 : 4),
        AspectRatio(
          aspectRatio: 1,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(compact ? 7 : 9),
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isSelected ? selectedColor : surfaceColor,
                borderRadius: BorderRadius.circular(compact ? 7 : 9),
                border: Border.all(
                  color: isSelected
                      ? selectedColor
                      : (isToday ? tealColor : outlineColor),
                  width: isToday && !isSelected ? 1.5 : 1,
                ),
              ),
              child: Text(
                '${date.day}',
                style: TextStyle(
                  color: isSelected ? Colors.white : textColor,
                  fontWeight: isSelected || isToday
                      ? FontWeight.w700
                      : FontWeight.w500,
                  fontSize: compact ? 12 : 14,
                ),
              ),
            ),
          ),
        ),
        SizedBox(height: compact ? 2 : 4),
        if (hasEvents)
          Container(
            key: ValueKey(
              'dashboard-calendar-event-indicator-${date.year}-${date.month}-${date.day}',
            ),
            width: compact ? 3 : 4,
            height: compact ? 3 : 4,
            decoration: BoxDecoration(color: tealColor, shape: BoxShape.circle),
          )
        else
          SizedBox(height: compact ? 3 : 4),
      ],
    );
  }
}

class _MonthView extends StatelessWidget {
  const _MonthView({
    required this.currentDate,
    required this.selectedDate,
    required this.meetings,
    required this.isTamil,
    required this.isSinhala,
    required this.colors,
    required this.onSelectDate,
    required this.selectedColor,
    required this.tealColor,
  });

  final DateTime currentDate;
  final DateTime selectedDate;
  final List<MeetingModel> meetings;
  final bool isTamil;
  final bool isSinhala;
  final ColorScheme colors;
  final ValueChanged<DateTime> onSelectDate;
  final Color selectedColor;
  final Color tealColor;

  static const _enDays = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  static const _taDays = [
    'ஞாயி',
    'திங்',
    'செவ்',
    'புதன்',
    'வியா',
    'வெள்',
    'சனி',
  ];
  static const _siDays = ['ඉරි', 'සඳු', 'අඟ', 'බදා', 'බ්‍රහ', 'සිකු', 'සෙන'];
  @override
  Widget build(BuildContext context) {
    final firstOfMonth = DateTime(currentDate.year, currentDate.month, 1);
    final daysInMonth = DateTime(
      currentDate.year,
      currentDate.month + 1,
      0,
    ).day;
    final startWeekday = firstOfMonth.weekday % 7;

    return Column(
      children: [
        Row(
          children: List.generate(7, (index) {
            return Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    isTamil
                        ? _taDays[index]
                        : isSinhala
                        ? _siDays[index]
                        : _enDays[index],
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 5,
            crossAxisSpacing: 5,
            childAspectRatio: 1,
          ),
          itemCount: startWeekday + daysInMonth,
          itemBuilder: (context, index) {
            if (index < startWeekday) return const SizedBox();

            final dayNumber = index - startWeekday + 1;
            final date = DateTime(
              currentDate.year,
              currentDate.month,
              dayNumber,
            );
            final isSelected = DateUtils.isSameDay(date, selectedDate);
            final isToday = DateUtils.isSameDay(date, DateTime.now());
            final hasMeetings = meetings.any(
              (meeting) => DateUtils.isSameDay(meeting.scheduledTime, date),
            );

            return InkWell(
              onTap: () => onSelectDate(date),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSelected ? selectedColor : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isSelected
                        ? selectedColor
                        : (isToday ? tealColor : colors.outlineVariant),
                    width: isToday && !isSelected ? 1.5 : 1,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '$dayNumber',
                      style: TextStyle(
                        color: isSelected
                            ? Colors.white
                            : (isToday ? tealColor : colors.onSurface),
                        fontWeight: isSelected || isToday
                            ? FontWeight.w700
                            : FontWeight.w500,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 3),
                    if (hasMeetings)
                      Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: isSelected ? Colors.white : tealColor,
                          shape: BoxShape.circle,
                        ),
                      )
                    else
                      const SizedBox(height: 5),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _YearView extends StatelessWidget {
  const _YearView({
    required this.currentDate,
    required this.meetings,
    required this.isTamil,
    required this.isSinhala,
    required this.colors,
    required this.onSelectMonth,
    required this.selectedColor,
    required this.tealColor,
  });

  final DateTime currentDate;
  final List<MeetingModel> meetings;
  final bool isTamil;
  final bool isSinhala;
  final ColorScheme colors;
  final ValueChanged<int> onSelectMonth;
  final Color selectedColor;
  final Color tealColor;

  static const _enMonths = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  static const _taMonths = [
    'ஜன',
    'பிப்',
    'மார்',
    'ஏப்',
    'மே',
    'ஜூன்',
    'ஜூலை',
    'ஆக',
    'செப்',
    'அக்',
    'நவ',
    'டிச',
  ];
  static const _siMonths = [
    'ජන',
    'පෙබ',
    'මාර්',
    'අප්‍රේ',
    'මැයි',
    'ජූනි',
    'ජූලි',
    'අගෝ',
    'සැප්',
    'ඔක්',
    'නොවැ',
    'දෙසැ',
  ];

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        childAspectRatio: 1.35,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      itemCount: 12,
      itemBuilder: (context, index) {
        final month = index + 1;
        final isSelectedMonth = currentDate.month == month;
        final hasEvents = meetings.any((meeting) {
          final t = meeting.scheduledTime;
          return t.year == currentDate.year && t.month == month;
        });

        return InkWell(
          onTap: () => onSelectMonth(month),
          borderRadius: BorderRadius.circular(8),
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isSelectedMonth
                  ? selectedColor
                  : colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isSelectedMonth ? selectedColor : colors.outlineVariant,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  isTamil
                      ? _taMonths[index]
                      : isSinhala
                      ? _siMonths[index]
                      : _enMonths[index],
                  style: TextStyle(
                    color: isSelectedMonth ? Colors.white : colors.onSurface,
                    fontWeight: isSelectedMonth
                        ? FontWeight.w700
                        : FontWeight.w500,
                    fontSize: 13,
                  ),
                ),
                if (hasEvents) ...[
                  const SizedBox(height: 4),
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: isSelectedMonth ? Colors.white : tealColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard({
    required this.meetings,
    required this.groups,
    required this.selectedDate,
    required this.isTamil,
    required this.isSinhala,
    required this.isDark,
  });

  final List<MeetingModel> meetings;
  final List<GroupModel> groups;
  final DateTime selectedDate;
  final bool isTamil;
  final bool isSinhala;
  final bool isDark;

  Future<void> _launchMeeting(
    BuildContext context,
    MeetingModel meeting,
  ) async {
    final uri = Uri.tryParse(meeting.meetingUrl);
    if (uri == null || !await canLaunchUrl(uri)) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isTamil
                  ? 'கூட்ட இணைப்பைத் திறக்க முடியவில்லை.'
                  : isSinhala
                  ? 'රැස්වීම් සබැඳිය විවෘත කළ නොහැක.'
                  : 'Unable to open the meeting link.',
            ),
          ),
        );
      }
      return;
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Widget _meetingCard(
    BuildContext context,
    MeetingModel meeting,
    ColorScheme colors,
  ) {
    final meetingGroup = groups
        .where(
          (group) =>
              group.name.trim().toLowerCase() ==
              meeting.groupName.trim().toLowerCase(),
        )
        .firstOrNull;
    final subject = _groupCustomField(meetingGroup, 'Subject');
    final grade = _groupCustomField(meetingGroup, 'Grade');
    final meetingSubject = subject.isEmpty ? meeting.title : subject;
    final meetingLabel = grade.isEmpty
        ? meetingSubject
        : '$meetingSubject - $grade';
    final meetingEndTime = meeting.scheduledTime.add(
      Duration(minutes: meeting.durationMinutes),
    );

    return Container(
      key: ValueKey('dashboard-meeting-item-card-${meeting.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? AppColors.lineDark : AppColors.lineLight,
        ),
      ),
      child: Row(
        children: [
          const Icon(AppIcons.meetings, color: AppColors.accent, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  meetingLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  '${DateFormat('h.mm a').format(meeting.scheduledTime)} - ${DateFormat('h.mm a').format(meetingEndTime)}',
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: () => _launchMeeting(context, meeting),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              minimumSize: Size.zero,
            ),
            child: Text(
              isTamil
                  ? 'இணையவும்'
                  : isSinhala
                  ? 'එක්වන්න'
                  : 'Join meet',
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final isToday =
        selectedDate.year == today.year &&
        selectedDate.month == today.month &&
        selectedDate.day == today.day;
    final colors = Theme.of(context).colorScheme;

    return Container(
      key: const ValueKey('dashboard-today-meeting-card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? AppColors.lineDark : AppColors.lineLight,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isToday
                ? (isTamil
                      ? 'இன்றைய கூட்டம்'
                      : isSinhala
                      ? 'අද රැස්වීම'
                      : "Today's meeting")
                : (isTamil
                      ? 'தேர்ந்தெடுத்த நாளின் கூட்டம்'
                      : isSinhala
                      ? 'තෝරාගත් දින රැස්වීම'
                      : 'Meeting on selected day'),
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          if (meetings.isEmpty)
            Text(
              isTamil
                  ? 'இந்த நாளுக்கு கூட்டங்கள் இல்லை.'
                  : isSinhala
                  ? 'මෙම දිනයට රැස්වීම් නැත.'
                  : 'No meetings scheduled for this day.',
              style: TextStyle(color: colors.onSurfaceVariant),
            )
          else
            for (var index = 0; index < meetings.length; index++) ...[
              _meetingCard(context, meetings[index], colors),
              if (index < meetings.length - 1) const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }
}

class _GroupCards extends StatelessWidget {
  const _GroupCards({
    required this.groups,
    required this.members,
    required this.isTamil,
    required this.isSinhala,
    required this.onGroupSelected,
    required this.onAddGroup,
    required this.onEditGroup,
    required this.onDeleteGroup,
  });

  final List<GroupModel> groups;
  final List<MemberModel> members;
  final bool isTamil;
  final bool isSinhala;
  final ValueChanged<GroupModel> onGroupSelected;
  final VoidCallback onAddGroup;
  final ValueChanged<GroupModel> onEditGroup;
  final ValueChanged<GroupModel> onDeleteGroup;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth > 520 ? 520.0 : constraints.maxWidth;
        return Align(
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: width,
            child: GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 1.1,
              ),
              itemCount: groups.length + 1,
              itemBuilder: (context, index) {
                if (index == groups.length) {
                  return _AddGroupCard(
                    isTamil: isTamil,
                    isSinhala: isSinhala,
                    onTap: onAddGroup,
                  );
                }
                final group = groups[index];
                return _GroupCard(
                  group: group,
                  memberCount: members
                      .where((member) => memberBelongsToGroup(member, group))
                      .length,
                  isTamil: isTamil,
                  isSinhala: isSinhala,
                  onTap: () => onGroupSelected(group),
                  onEdit: () => onEditGroup(group),
                  onDelete: () => onDeleteGroup(group),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _NewGroupDetails {
  const _NewGroupDetails({
    required this.name,
    required this.grade,
    required this.description,
  });

  final String name;
  final String grade;
  final String description;
}

class _CreateGroupSheet extends StatefulWidget {
  const _CreateGroupSheet({required this.isDark});

  final bool isDark;

  @override
  State<_CreateGroupSheet> createState() => _CreateGroupSheetState();
}

class _CreateGroupSheetState extends State<_CreateGroupSheet> {
  static const _teal = Color(0xFF148F77);
  static const _navy = Color(0xFF1E293B);
  static const _border = Color(0xFFE2E8F0);

  final _nameController = TextEditingController();
  final _gradeController = TextEditingController();
  final _descriptionController = TextEditingController();
  String? _nameError;

  @override
  void dispose() {
    _nameController.dispose();
    _gradeController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _createGroup() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Enter a group name.');
      return;
    }

    Navigator.of(context).pop(
      _NewGroupDetails(
        name: name,
        grade: _gradeController.text.trim(),
        description: _descriptionController.text.trim(),
      ),
    );
  }

  InputDecoration _decoration(String label, {String? hint, String? error}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      errorText: error,
      labelStyle: TextStyle(color: widget.isDark ? AppColors.inkDark : _navy),
      hintStyle: TextStyle(
        color: widget.isDark ? AppColors.mutedDark : const Color(0xFF94A3B8),
      ),
      filled: true,
      fillColor: widget.isDark ? AppColors.surfaceDark : Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(
          color: widget.isDark ? AppColors.lineDark : _border,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _teal, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.danger, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Create group',
                    style: TextStyle(
                      color: widget.isDark ? AppColors.headingDark : _navy,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('dashboard-create-group-close'),
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(
                    Icons.close,
                    color: widget.isDark ? AppColors.headingDark : _navy,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('dashboard-create-group-name'),
              controller: _nameController,
              onChanged: (_) {
                if (_nameError != null) setState(() => _nameError = null);
              },
              style: TextStyle(
                color: widget.isDark ? AppColors.headingDark : _navy,
              ),
              textCapitalization: TextCapitalization.words,
              decoration: _decoration(
                'Name',
                hint: 'Group name',
                error: _nameError,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const ValueKey('dashboard-create-group-grade'),
              controller: _gradeController,
              style: TextStyle(
                color: widget.isDark ? AppColors.headingDark : _navy,
              ),
              textCapitalization: TextCapitalization.words,
              decoration: _decoration('Grade', hint: 'e.g. Grade 10'),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const ValueKey('dashboard-create-group-description'),
              controller: _descriptionController,
              style: TextStyle(
                color: widget.isDark ? AppColors.headingDark : _navy,
              ),
              minLines: 3,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: _decoration(
                'Description',
                hint: 'Add a short description',
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 50,
              child: FilledButton(
                key: const ValueKey('dashboard-create-group-submit'),
                onPressed: _createGroup,
                style: FilledButton.styleFrom(
                  backgroundColor: _teal,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text(
                  'Create',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddGroupCard extends StatelessWidget {
  const _AddGroupCard({
    required this.isTamil,
    required this.isSinhala,
    required this.onTap,
  });

  final bool isTamil;
  final bool isSinhala;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      key: const ValueKey('dashboard-add-group-card'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: colors.outlineVariant),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.add_circle_outline_rounded,
                  color: AppColors.accent,
                  size: 34,
                ),
                const SizedBox(height: 4),
                Text(
                  isTamil
                      ? 'குழு சேர்'
                      : isSinhala
                      ? 'කණ්ඩායම එක් කරන්න'
                      : 'Add group',
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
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

class _GroupCard extends StatefulWidget {
  const _GroupCard({
    required this.group,
    required this.memberCount,
    required this.isTamil,
    required this.isSinhala,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  final GroupModel group;
  final int memberCount;
  final bool isTamil;
  final bool isSinhala;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  State<_GroupCard> createState() => _GroupCardState();
}

class _GroupCardState extends State<_GroupCard> {
  Uint8List? _imageBytes;

  Future<void> _pickGroupImage() async {
    try {
      final selectedFile = await FilePicker.pickFile(type: FileType.image);
      if (selectedFile == null) return;

      final bytes = await selectedFile.readAsBytes();
      if (!mounted) return;
      if (bytes.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.isTamil
                  ? 'தேர்ந்தெடுத்த படத்தைப் படிக்க முடியவில்லை.'
                  : widget.isSinhala
                  ? 'තෝරාගත් රූපය කියවිය නොහැකි විය.'
                  : 'Could not read the selected image.',
            ),
          ),
        );
        return;
      }

      setState(() => _imageBytes = bytes);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.isTamil
                ? 'குழு படத்தைச் சேர்க்க முடியவில்லை: $error'
                : widget.isSinhala
                ? 'කණ්ඩායම් රූපය එක් කළ නොහැක: $error'
                : 'Could not add group image: $error',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final group = widget.group;
    final grade = _groupCustomField(group, 'Grade');
    final subject = _groupCustomField(group, 'Subject');
    final imageBytes = _imageBytes;

    return Card(
      key: ValueKey('dashboard-group-card-${group.id}'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                key: ValueKey('dashboard-group-card-header-${group.id}'),
                width: double.infinity,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF8DA5AC), Color(0xFFB7C7CA)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (imageBytes != null)
                      Positioned.fill(
                        child: Image.memory(imageBytes, fit: BoxFit.cover),
                      )
                    else ...[
                      Positioned(
                        left: -18,
                        top: -34,
                        child: CircleAvatar(
                          radius: 54,
                          backgroundColor: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                      Positioned(
                        right: -14,
                        bottom: -40,
                        child: CircleAvatar(
                          radius: 60,
                          backgroundColor: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                      const Icon(
                        Icons.auto_stories_outlined,
                        color: Colors.white,
                        size: 25,
                      ),
                    ],
                    Positioned(
                      left: 8,
                      top: 8,
                      child: PopupMenuButton<_GroupCardAction>(
                        key: ValueKey('dashboard-group-menu-${group.id}'),
                        tooltip: widget.isTamil
                            ? 'மேலும் விருப்பங்கள்'
                            : widget.isSinhala
                            ? 'තවත් විකල්ප'
                            : 'More options',
                        color: Colors.white,
                        surfaceTintColor: Colors.transparent,
                        elevation: 6,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        offset: const Offset(0, 40),
                        padding: EdgeInsets.zero,
                        child: Container(
                          key: ValueKey(
                            'dashboard-group-menu-button-${group.id}',
                          ),
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.more_vert_rounded,
                            color: AppColors.accent,
                            size: 20,
                          ),
                        ),
                        onSelected: (action) {
                          switch (action) {
                            case _GroupCardAction.edit:
                              widget.onEdit();
                            case _GroupCardAction.delete:
                              widget.onDelete();
                          }
                        },
                        itemBuilder: (context) => [
                          PopupMenuItem(
                            value: _GroupCardAction.edit,
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.edit_outlined,
                                  color: Color(0xFF334155),
                                  size: 20,
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  widget.isTamil
                                      ? 'திருத்து'
                                      : widget.isSinhala
                                      ? 'සංස්කරණය කරන්න'
                                      : 'Edit',
                                  style: const TextStyle(
                                    color: Color(0xFF334155),
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: _GroupCardAction.delete,
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.delete_outline,
                                  color: AppColors.danger,
                                  size: 20,
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  widget.isTamil
                                      ? 'நீக்கு'
                                      : widget.isSinhala
                                      ? 'මකන්න'
                                      : 'Delete',
                                  style: const TextStyle(
                                    color: Color(0xFF334155),
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: IconButton(
                        key: ValueKey(
                          'dashboard-group-image-button-${group.id}',
                        ),
                        tooltip: widget.isTamil
                            ? 'படம் சேர்க்கவும்'
                            : widget.isSinhala
                            ? 'රූපයක් එක් කරන්න'
                            : 'Add group image',
                        style: IconButton.styleFrom(
                          foregroundColor: AppColors.accent,
                          backgroundColor: Colors.transparent,
                          fixedSize: const Size(40, 40),
                          minimumSize: const Size(40, 40),
                          maximumSize: const Size(40, 40),
                          padding: EdgeInsets.zero,
                          shape: const CircleBorder(),
                        ),
                        onPressed: _pickGroupImage,
                        icon: Icon(
                          Icons.add_circle_outline_rounded,
                          key: ValueKey(
                            'dashboard-group-action-icon-${group.id}',
                          ),
                          color: AppColors.accent,
                          size: 24,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          widget.isTamil
                              ? 'தரம்'
                              : widget.isSinhala
                              ? 'ශ්‍රේණිය'
                              : 'Grade',
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            grade.isEmpty ? '—' : grade,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: TextStyle(
                              color: colors.onSurface,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      key: ValueKey('dashboard-group-subject-${group.id}'),
                      subject.isEmpty ? group.name : subject,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: theme.brightness == Brightness.dark
                            ? colors.onSurface
                            : AppColors.brandBlue,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        Icon(
                          Icons.groups_outlined,
                          size: 16,
                          color: colors.onSurfaceVariant,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          widget.isTamil
                              ? '${widget.memberCount} உறுப்பினர்கள்'
                              : widget.isSinhala
                              ? 'සාමාජිකයින් ${widget.memberCount}'
                              : '${widget.memberCount} members',
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
