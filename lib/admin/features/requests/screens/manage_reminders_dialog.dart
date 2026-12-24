import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import 'reminder_localizations.dart';

import 'package:material_ui/material_ui.dart';

import '../../../../services/member_reminder_service.dart';
import 'member_reminder_dialog.dart';

class ManageRemindersDialog extends ConsumerStatefulWidget {
  final String teacherEmail;
  final String teacherName;
  final String studentEmail;

  const ManageRemindersDialog({
    super.key,
    required this.teacherEmail,
    required this.teacherName,
    required this.studentEmail,
  });

  @override
  ConsumerState<ManageRemindersDialog> createState() =>
      _ManageRemindersDialogState();
}

class _ManageRemindersDialogState extends ConsumerState<ManageRemindersDialog> {
  String _tr(String key) {
    return reminderUiText(ref.read(languageProvider), key);
  }

  late final _stream = MemberReminderService.watchTeacher(widget.teacherEmail);

  bool _busy = false;

  Future<void> _remove(MemberReminder reminder) async {
    if (_busy) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_tr('Remove Reminder?')),
        content: Text(
          _tr('This reminder will no longer appear on the member home page.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(_tr('Remove')),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);

    try {
      await MemberReminderService.remove(reminder.id);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_tr('Could not remove reminder.'))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit(MemberReminder reminder) async {
    if (_busy) return;

    String editedMessage = reminder.message;

    String type = reminder.type;
    String duration = reminder.duration;

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: Text(_tr('Edit Reminder')),
          content: SizedBox(
            width: 320,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    children: ['Payment', 'Class', 'Other']
                        .map(
                          (value) => ChoiceChip(
                            label: Text(_tr(value)),
                            selected: type == value,
                            onSelected: (_) => refresh(() => type = value),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    initialValue: reminder.message,
                    onChanged: (value) => editedMessage = value,
                    maxLines: 4,
                    maxLength: 1000,
                    decoration: InputDecoration(
                      labelText: _tr('Message'),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  Wrap(
                    spacing: 6,
                    children: [
                      ChoiceChip(
                        label: Text(_tr('24 Hours')),
                        selected: duration == '24h',
                        onSelected: (_) => refresh(() => duration = '24h'),
                      ),
                      ChoiceChip(
                        label: Text(_tr('Until Admin removes it')),
                        selected: duration == 'permanent',
                        onSelected: (_) =>
                            refresh(() => duration = 'permanent'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(_tr('Cancel')),
            ),
            FilledButton(
              onPressed: () {
                if (editedMessage.trim().isNotEmpty) {
                  Navigator.pop(dialogContext, true);
                }
              },
              child: Text(_tr('Save')),
            ),
          ],
        ),
      ),
    );

    final message = editedMessage.trim();

    if (result != true || !mounted) return;

    setState(() => _busy = true);

    try {
      await MemberReminderService.update(
        reminderId: reminder.id,
        type: type,
        message: message,
        duration: duration,
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_tr('Could not update reminder.'))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() async {
    await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: false,
      builder: (_) => MemberReminderDialog(
        studentEmail: widget.studentEmail,
        teacherName: widget.teacherName,
        teacherEmail: widget.teacherEmail,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(languageProvider);
    final colors = Theme.of(context).colorScheme;

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      title: Text(_tr('Manage Reminders'), style: TextStyle(fontSize: 18)),
      content: SizedBox(
        width: 340,
        height: 340,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.studentEmail,
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: StreamBuilder<List<MemberReminder>>(
                stream: _stream,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Text(_tr('Could not load reminders.')),
                    );
                  }

                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final reminders = snapshot.data!
                      .where((item) => item.studentEmail == widget.studentEmail)
                      .toList();

                  if (reminders.isEmpty) {
                    return Center(child: Text(_tr('No reminders yet.')));
                  }

                  return ListView.builder(
                    itemCount: reminders.length,
                    itemBuilder: (context, index) {
                      final item = reminders[index];

                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _tr('${item.type} Reminder'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(item.message),
                              const SizedBox(height: 8),
                              Text(
                                !item.isActive
                                    ? _tr('Expired')
                                    : item.duration == 'permanent'
                                    ? _tr('Until removed')
                                    : _tr('24 Hours'),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              Wrap(
                                alignment: WrapAlignment.end,
                                children: [
                                  TextButton(
                                    onPressed: _busy ? null : () => _edit(item),
                                    child: Text(_tr('Edit')),
                                  ),
                                  TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _remove(item),
                                    child: Text(
                                      _tr('Remove'),
                                      style: TextStyle(color: colors.error),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(_tr('Close')),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _add,
          icon: const Icon(Icons.add, size: 18),
          label: Text(_tr('New Reminder')),
        ),
      ],
    );
  }
}

