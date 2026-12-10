import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/localization/admin_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../models/app_models.dart';
import '../../../models/group_learning_models.dart';
import '../widgets/group_action_panel.dart';
import '../widgets/group_activity_navigation.dart';

class GroupMeetingsScreen extends ConsumerStatefulWidget {
  const GroupMeetingsScreen({
    super.key,
    required this.groupId,
    this.embedded = false,
  });

  final String groupId;
  final bool embedded;

  @override
  ConsumerState<GroupMeetingsScreen> createState() =>
      _GroupMeetingsScreenState();
}

class _GroupMeetingsScreenState extends ConsumerState<GroupMeetingsScreen> {
  String _text(String language, String english, String tamil, String sinhala) {
    return adminUiText(
      language,
      english: english,
      tamil: tamil,
      sinhala: sinhala,
    );
  }

  Future<void> _editMeeting(
    String language,
    List<MemberModel> members, {
    GroupScheduledMeeting? existing,
  }) async {
    final meeting = await showDialog<GroupScheduledMeeting>(
      context: context,
      builder: (context) => _MeetingEditorDialog(
        groupId: widget.groupId,
        language: language,
        members: members,
        existing: existing,
      ),
    );
    if (meeting == null || !mounted) return;

    final current = ref.read(groupScheduledMeetingsProvider);
    final updated = existing == null
        ? [meeting, ...current]
        : current
              .map((item) => item.id == meeting.id ? meeting : item)
              .toList();
    await _saveMeetings(updated, language);
  }

  Future<void> _deleteMeeting(
    GroupScheduledMeeting meeting,
    String language,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          _text(
            language,
            'Delete meeting?',
            'கூட்டத்தை நீக்கவா?',
            'රැස්වීම මකන්නද?',
          ),
        ),
        content: Text(
          _text(
            language,
            'Delete "${meeting.title}" from this group?',
            '"${meeting.title}" கூட்டத்தை இந்தக் குழுவிலிருந்து நீக்கவா?',
            '"${meeting.title}" මෙම කණ්ඩායමෙන් මකන්නද?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(_text(language, 'Cancel', 'ரத்து', 'අවලංගු කරන්න')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            child: Text(_text(language, 'Delete', 'நீக்கு', 'මකන්න')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final updated = ref
        .read(groupScheduledMeetingsProvider)
        .where((item) => item.id != meeting.id)
        .toList();
    await _saveMeetings(updated, language);
  }

  Future<void> _saveMeetings(
    List<GroupScheduledMeeting> meetings,
    String language,
  ) async {
    try {
      await ref.read(storageServiceProvider).saveGroupMeetings(meetings);
      ref.read(groupScheduledMeetingsProvider.notifier).state = meetings;
      _syncDashboardMeetings(meetings);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _text(
              language,
              'Meeting saved.',
              'கூட்டம் சேமிக்கப்பட்டது.',
              'රැස්වීම සුරැකුණි.',
            ),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _text(
              language,
              'Could not save meeting: $error',
              'கூட்டத்தைச் சேமிக்க முடியவில்லை: $error',
              'රැස්වීම සුරැකිය නොහැකි විය: $error',
            ),
          ),
        ),
      );
    }
  }

  void _syncDashboardMeetings(List<GroupScheduledMeeting> meetings) {
    final groups = ref.read(groupsProvider);
    final calendarMeetings = meetings.map((meeting) {
      final group = groups
          .where((item) => item.id == meeting.groupId)
          .firstOrNull;
      return MeetingModel(
        id: 'group-scheduled-${meeting.id}',
        title: meeting.title,
        groupName: group?.name ?? 'Group',
        scheduledTime: meeting.scheduledAt,
        durationMinutes: 60,
        meetingUrl: meeting.meetingLink,
        isLive: false,
      );
    });
    ref
        .read(meetingsProvider.notifier)
        .update(
          (current) => [
            ...current.where(
              (meeting) => !meeting.id.startsWith('group-scheduled-'),
            ),
            ...calendarMeetings,
          ],
        );
  }

  Future<void> _openMeetingLink(
    GroupScheduledMeeting meeting,
    String language,
  ) async {
    try {
      final uri = Uri.parse(meeting.meetingLink);
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
          mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _text(
                language,
                'Could not open meeting link.',
                'கூட்ட இணைப்பைத் திறக்க முடியவில்லை.',
                'රැස්වීම් සබැඳිය විවෘත කළ නොහැකි විය.',
              ),
            ),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _text(
              language,
              'Could not open meeting link: $error',
              'கூட்ட இணைப்பைத் திறக்க முடியவில்லை: $error',
              'රැස්වීම් සබැඳිය විවෘත කළ නොහැකි විය: $error',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(languageProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final meetings =
        ref
            .watch(groupScheduledMeetingsProvider)
            .where((meeting) => meeting.groupId == widget.groupId)
            .toList()
          ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    final allMembers = ref.watch(membersProvider);
    final group = ref
        .watch(groupsProvider)
        .where((item) => item.id == widget.groupId)
        .firstOrNull;
    final members = allMembers
        .where(
          (member) =>
              member.groupIds.contains(widget.groupId) ||
              member.groupId == widget.groupId ||
              (group != null && member.groupName == group.name),
        )
        .where((member) => member.email.trim().isNotEmpty)
        .toList();

    final pageContent = SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: EdgeInsets.all(widget.embedded ? 0 : 20),
            shrinkWrap: widget.embedded,
            physics: widget.embedded
                ? const NeverScrollableScrollPhysics()
                : null,
            children: [
              GroupActivityNavigation(
                groupId: widget.groupId,
                currentAction: GroupActivityAction.scheduleMeeting,
                showOtherActions: !widget.embedded,
                currentContent: GroupActionPanel(
                  icon: Icons.video_call_outlined,
                  label: _text(
                    language,
                    'Schedule Meeting',
                    'கூட்டத்தைத் திட்டமிடு',
                    'රැස්වීම සැලසුම් කරන්න',
                  ),
                  toggleTooltip: _text(
                    language,
                    'Show or hide details',
                    'விவரங்களைக் காட்டு அல்லது மறை',
                    'විස්තර පෙන්වන්න හෝ සඟවන්න',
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
                                  _text(
                                    language,
                                    'Meeting management',
                                    'கூட்ட மேலாண்மை',
                                    'රැස්වීම් කළමනාකරණය',
                                  ),
                                  style: TextStyle(
                                    color: isDark
                                        ? AppColors.headingDark
                                        : AppColors.headingLight,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (group != null)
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
                            tooltip: _text(
                              language,
                              'Schedule meeting',
                              'கூட்டத்தைத் திட்டமிடு',
                              'රැස්වීම සැලසුම් කරන්න',
                            ),
                            onPressed: () => _editMeeting(language, members),
                            icon: const Icon(Icons.add),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      if (meetings.isEmpty)
                        _MeetingEmptyCard(
                          isDark: isDark,
                          title: _text(
                            language,
                            'No scheduled meetings',
                            'திட்டமிடப்பட்ட கூட்டங்கள் இல்லை',
                            'සැලසුම් කළ රැස්වීම් නැත',
                          ),
                          message: _text(
                            language,
                            'Schedule a meeting and invite participants from this group.',
                            'இந்தக் குழுவிலிருந்து பங்கேற்பாளர்களை அழைத்து கூட்டத்தைத் திட்டமிடுங்கள்.',
                            'මෙම කණ්ඩායමේ සහභාගිවන්නන්ට ආරාධනා කර රැස්වීමක් සැලසුම් කරන්න.',
                          ),
                          actionLabel: _text(
                            language,
                            'Schedule meeting',
                            'கூட்டத்தைத் திட்டமிடு',
                            'රැස්වීම සැලසුම් කරන්න',
                          ),
                          onAction: () => _editMeeting(language, members),
                        )
                      else
                        for (final meeting in meetings)
                          _MeetingCard(
                            meeting: meeting,
                            language: language,
                            isDark: isDark,
                            text: _text,
                            onEdit: () => _editMeeting(
                              language,
                              members,
                              existing: meeting,
                            ),
                            onDelete: () => _deleteMeeting(meeting, language),
                            onOpenLink: () =>
                                _openMeetingLink(meeting, language),
                          ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (widget.embedded) return pageContent;
    return Scaffold(
      backgroundColor: isDark ? AppColors.bgDark : AppColors.bgLight,
      body: pageContent,
    );
  }
}

class _MeetingCard extends StatelessWidget {
  const _MeetingCard({
    required this.meeting,
    required this.language,
    required this.isDark,
    required this.text,
    required this.onEdit,
    required this.onDelete,
    required this.onOpenLink,
  });

  final GroupScheduledMeeting meeting;
  final String language;
  final bool isDark;
  final String Function(String, String, String, String) text;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onOpenLink;

  @override
  Widget build(BuildContext context) {
    final ink = isDark ? AppColors.inkDark : AppColors.inkLight;
    final muted = isDark ? AppColors.mutedDark : AppColors.mutedLight;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: isDark ? AppColors.cardDark : AppColors.cardLight,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isDark ? AppColors.lineDark : AppColors.lineLight,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: AppColors.infoBg,
                  foregroundColor: AppColors.info,
                  child: const Icon(Icons.video_call_outlined),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        meeting.title,
                        style: TextStyle(
                          color: ink,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        DateFormat('EEE, d MMM yyyy · h:mm a')
                            .format(meeting.scheduledAt),
                        style: TextStyle(color: muted),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: text(
                    language,
                    'Meeting actions',
                    'செயல்கள்',
                    'ක්‍රියා',
                  ),
                  onSelected: (action) {
                    if (action == 'edit') onEdit();
                    if (action == 'delete') onDelete();
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'edit',
                      child: Text(
                        text(language, 'Edit', 'திருத்து', 'සංස්කරණය'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(text(language, 'Delete', 'நீக்கு', 'මකන්න')),
                    ),
                  ],
                ),
              ],
            ),
            if (meeting.description.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(meeting.description, style: TextStyle(color: ink)),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.people_outline, size: 18, color: muted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    text(
                      language,
                      '${meeting.participantEmails.length} participants',
                      '${meeting.participantEmails.length} பங்கேற்பாளர்கள்',
                      '${meeting.participantEmails.length} සහභාගිවන්නන්',
                    ),
                    style: TextStyle(color: muted),
                  ),
                ),
                TextButton.icon(
                  onPressed: onOpenLink,
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: Text(text(language, 'Join link', 'இணைப்பு', 'සබැඳිය')),
                ),
              ],
            ),
            SelectableText(
              meeting.meetingLink,
              style: const TextStyle(color: AppColors.accent, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _MeetingEmptyCard extends StatelessWidget {
  const _MeetingEmptyCard({
    required this.isDark,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final bool isDark;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final ink = isDark ? AppColors.inkDark : AppColors.inkLight;
    final muted = isDark ? AppColors.mutedDark : AppColors.mutedLight;
    return Card(
      color: isDark ? AppColors.cardDark : AppColors.cardLight,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isDark ? AppColors.lineDark : AppColors.lineLight,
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
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: ink,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: muted),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.add),
              label: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }
}

class _MeetingEditorDialog extends StatefulWidget {
  const _MeetingEditorDialog({
    required this.groupId,
    required this.language,
    required this.members,
    this.existing,
  });

  final String groupId;
  final String language;
  final List<MemberModel> members;
  final GroupScheduledMeeting? existing;

  @override
  State<_MeetingEditorDialog> createState() => _MeetingEditorDialogState();
}

class _MeetingEditorDialogState extends State<_MeetingEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _linkController;
  late final TextEditingController _participantController;
  late DateTime _scheduledAt;
  late Set<String> _participants;
  String? _participantError;

  String _text(String english, String tamil, String sinhala) => adminUiText(
    widget.language,
    english: english,
    tamil: tamil,
    sinhala: sinhala,
  );

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _titleController = TextEditingController(text: existing?.title ?? '');
    _descriptionController = TextEditingController(
      text: existing?.description ?? '',
    );
    _linkController = TextEditingController(text: existing?.meetingLink ?? '');
    _participantController = TextEditingController();
    _scheduledAt =
        existing?.scheduledAt ?? DateTime.now().add(const Duration(hours: 1));
    _participants = existing?.participantEmails.toSet() ?? {};
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _linkController.dispose();
    _participantController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _scheduledAt,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _scheduledAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _scheduledAt.hour,
        _scheduledAt.minute,
      );
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_scheduledAt),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _scheduledAt = DateTime(
        _scheduledAt.year,
        _scheduledAt.month,
        _scheduledAt.day,
        picked.hour,
        picked.minute,
      );
    });
  }

  void _addParticipant() {
    final email = _participantController.text.trim().toLowerCase();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() {
        _participantError = _text(
          'Enter a valid email address.',
          'சரியான மின்னஞ்சல் முகவரியை உள்ளிடவும்.',
          'වලංගු විද්‍යුත් තැපැල් ලිපිනයක් ඇතුළත් කරන්න.',
        );
      });
      return;
    }
    if (_participants.contains(email)) {
      setState(() {
        _participantError = _text(
          'This participant is already selected.',
          'இந்தப் பங்கேற்பாளர் ஏற்கனவே தேர்ந்தெடுக்கப்பட்டுள்ளார்.',
          'මෙම සහභාගිවන්නා දැනටමත් තෝරා ඇත.',
        );
      });
      return;
    }
    setState(() {
      _participants.add(email);
      _participantController.clear();
      _participantError = null;
    });
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    if (_participants.isEmpty) {
      setState(() {
        _participantError = _text(
          'Select or add at least one participant.',
          'குறைந்தது ஒரு பங்கேற்பாளரைத் தேர்ந்தெடுக்கவும் அல்லது சேர்க்கவும்.',
          'අවම වශයෙන් එක් සහභාගිවන්නෙකු තෝරන්න හෝ එක් කරන්න.',
        );
      });
      return;
    }

    final now = DateTime.now();
    Navigator.pop(
      context,
      GroupScheduledMeeting(
        id: widget.existing?.id ?? 'meeting_${now.microsecondsSinceEpoch}',
        groupId: widget.groupId,
        title: _titleController.text.trim(),
        description: _descriptionController.text.trim(),
        scheduledAt: _scheduledAt,
        participantEmails: _participants.toList()..sort(),
        meetingLink: _linkController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = isDark ? AppColors.lineDark : AppColors.lineLight;
    return Dialog(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 540,
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.existing == null
                            ? _text(
                                'Schedule meeting',
                                'கூட்டத்தைத் திட்டமிடு',
                                'රැස්වීම සැලසුම් කරන්න',
                              )
                            : _text(
                                'Edit meeting',
                                'கூட்டத்தைத் திருத்து',
                                'රැස්වීම සංස්කරණය',
                              ),
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: _text('Close', 'மூடு', 'වසන්න'),
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: border),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        key: const ValueKey('group-meeting-title'),
                        controller: _titleController,
                        decoration: InputDecoration(
                          labelText: _text(
                            'Meeting title',
                            'கூட்டத் தலைப்பு',
                            'රැස්වීමේ මාතෘකාව',
                          ),
                          border: const OutlineInputBorder(),
                        ),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                            ? _text(
                                'Enter a meeting title.',
                                'கூட்டத் தலைப்பை உள்ளிடவும்.',
                                'රැස්වීමේ මාතෘකාවක් ඇතුළත් කරන්න.',
                              )
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const ValueKey('group-meeting-description'),
                        controller: _descriptionController,
                        decoration: InputDecoration(
                          labelText: _text(
                            'Description',
                            'விளக்கம்',
                            'විස්තරය',
                          ),
                          border: const OutlineInputBorder(),
                        ),
                        minLines: 2,
                        maxLines: 3,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _text(
                          'Date and time',
                          'தேதி மற்றும் நேரம்',
                          'දිනය සහ වේලාව',
                        ),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            key: const ValueKey('group-meeting-date'),
                            onPressed: _pickDate,
                            icon: const Icon(Icons.calendar_today_outlined),
                            label: Text(
                              DateFormat('EEE, d MMM yyyy')
                                  .format(_scheduledAt),
                            ),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey('group-meeting-time'),
                            onPressed: _pickTime,
                            icon: const Icon(Icons.schedule_outlined),
                            label: Text(
                              TimeOfDay.fromDateTime(_scheduledAt)
                                  .format(context),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const ValueKey('group-meeting-link'),
                        controller: _linkController,
                        decoration: InputDecoration(
                          labelText: _text(
                            'Meeting link',
                            'கூட்ட இணைப்பு',
                            'රැස්වීම් සබැඳිය',
                          ),
                          hintText: 'https://',
                          border: const OutlineInputBorder(),
                          prefixIcon: const Icon(Icons.link),
                        ),
                        keyboardType: TextInputType.url,
                        validator: (value) {
                          final uri = Uri.tryParse(value?.trim() ?? '');
                          if (uri == null ||
                              !['http', 'https'].contains(uri.scheme) ||
                              uri.host.isEmpty) {
                            return _text(
                              'Enter a valid http or https link.',
                              'சரியான http அல்லது https இணைப்பை உள்ளிடவும்.',
                              'වලංගු http හෝ https සබැඳියක් ඇතුළත් කරන්න.',
                            );
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 20),
                      Text(
                        _text(
                          'Participants',
                          'பங்கேற்பாளர்கள்',
                          'සහභාගිවන්නන්',
                        ),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (widget.members.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Text(
                            _text(
                              'No group members with email addresses yet. Add participants by email below.',
                              'மின்னஞ்சல் முகவரியுடன் குழு உறுப்பினர்கள் இல்லை. கீழே மின்னஞ்சல் மூலம் பங்கேற்பாளர்களைச் சேர்க்கவும்.',
                              'විද්‍යුත් තැපැල් ලිපින සහිත කණ්ඩායම් සාමාජිකයන් නැත. පහතින් සහභාගිවන්නන් එක් කරන්න.',
                            ),
                          ),
                        )
                      else
                        ...widget.members.map((member) {
                          final email = member.email.trim().toLowerCase();
                          return CheckboxListTile(
                            value: _participants.contains(email),
                            onChanged: (selected) => setState(() {
                              if (selected == true) {
                                _participants.add(email);
                              } else {
                                _participants.remove(email);
                              }
                              _participantError = null;
                            }),
                            title: Text(member.name),
                            subtitle: Text(email),
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                          );
                        }),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const ValueKey(
                                'group-meeting-add-participant',
                              ),
                              controller: _participantController,
                              keyboardType: TextInputType.emailAddress,
                              decoration: InputDecoration(
                                labelText: _text(
                                  'Add participant by email',
                                  'மின்னஞ்சல் மூலம் பங்கேற்பாளரைச் சேர்க்கவும்',
                                  'විද්‍යුත් තැපෑලෙන් සහභාගිවන්නෙකු එක් කරන්න',
                                ),
                                border: const OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            key: const ValueKey(
                              'group-meeting-add-participant-button',
                            ),
                            style: IconButton.styleFrom(
                              backgroundColor: AppColors.profileGreen,
                              foregroundColor: Colors.white,
                            ),
                            tooltip: _text(
                              'Add participant',
                              'சேர்',
                              'එක් කරන්න',
                            ),
                            onPressed: _addParticipant,
                            icon: const Icon(Icons.person_add_alt_1),
                          ),
                        ],
                      ),
                      if (_participantError != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _participantError!,
                          style: const TextStyle(color: AppColors.danger),
                        ),
                      ],
                      if (_participants.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: _participants
                              .map(
                                (email) => Chip(
                                  label: Text(email),
                                  onDeleted: () => setState(
                                    () => _participants.remove(email),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Divider(height: 1, color: border),
              Padding(
                padding: const EdgeInsets.all(16),
                child: OverflowBar(
                  alignment: MainAxisAlignment.end,
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(_text('Cancel', 'ரத்து', 'අවලංගු කරන්න')),
                    ),
                    FilledButton(
                      key: const ValueKey('group-meeting-save'),
                      onPressed: _save,
                      child: Text(
                        _text(
                          'Save meeting',
                          'கூட்டத்தைச் சேமி',
                          'රැස්වීම සුරකින්න',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
