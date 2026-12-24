import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import 'reminder_localizations.dart';

import 'package:material_ui/material_ui.dart';

import '../../../../services/member_reminder_service.dart';
import '../../../../services/firebase_identity_service.dart';

class MemberReminderDialog extends ConsumerStatefulWidget {
  final String studentEmail;
  final String teacherName;
  final String teacherEmail;

  const MemberReminderDialog({
    super.key,
    required this.studentEmail,
    required this.teacherName,
    required this.teacherEmail,
  });

  @override
  ConsumerState<MemberReminderDialog> createState() =>
      _MemberReminderDialogState();
}

class _MemberReminderDialogState extends ConsumerState<MemberReminderDialog> {
  String _tr(String key) {
    return reminderUiText(ref.read(languageProvider), key);
  }

  String _type = 'Payment';
  String _duration = '24h';
  bool _sending = false;
  String? _error;

  final _message = TextEditingController(
    text: 'Please complete your monthly class payment.',
  );

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending) return;

    final text = _message.text.trim();

    if (text.isEmpty || text.length > 1000) {
      setState(() => _error = 'Enter a valid message.');
      return;
    }

    setState(() {
      _sending = true;
      _error = null;
    });

    try {
      final email = await FirebaseIdentityService.currentEmail();

      if (!mounted) return;

      if (email == null || email != widget.teacherEmail) {
        throw StateError('Invalid teacher account.');
      }

      await MemberReminderService.send(
        teacherEmail: email,
        teacherName: widget.teacherName,
        studentEmail: widget.studentEmail,
        type: _type,
        message: text,
        duration: _duration,
      );

      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e, stackTrace) {
      print('SEND REMINDER ERROR: $e');
      print(stackTrace);

      if (!mounted) return;

      setState(() {
        _sending = false;
        _error = 'Could not send reminder: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(languageProvider);
    final colors = Theme.of(context).colorScheme;

    return PopScope(
      canPop: !_sending,
      child: AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        title: Text(_tr('Send Reminder'), style: TextStyle(fontSize: 18)),
        content: SizedBox(
          width: 320,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_tr('To')}: ${widget.studentEmail}',
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                Text(_tr('Reminder type')),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: ['Payment', 'Class', 'Other']
                      .map(
                        (type) => ChoiceChip(
                          label: Text(_tr(type)),
                          selected: _type == type,
                          onSelected: _sending
                              ? null
                              : (_) {
                                  setState(() {
                                    _type = type;
                                    _message.text = switch (type) {
                                      'Payment' => 'Please complete your monthly class payment.',
                                      'Class' =>
                                        'Please attend your scheduled class.',
                                      _ => '',
                                    };
                                  });
                                },
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _message,
                  enabled: !_sending,
                  maxLines: 4,
                  maxLength: 1000,
                  decoration: InputDecoration(
                    labelText: _tr('Message'),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                Text(_tr('Reminder duration')),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: Text(_tr('24 Hours')),
                      selected: _duration == '24h',
                      onSelected: _sending
                          ? null
                          : (_) => setState(() => _duration = '24h'),
                    ),
                    ChoiceChip(
                      label: Text(_tr('Until Admin removes it')),
                      selected: _duration == 'permanent',
                      onSelected: _sending
                          ? null
                          : (_) => setState(() => _duration = 'permanent'),
                    ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_tr(_error!), style: TextStyle(color: colors.error)),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _sending ? null : () => Navigator.pop(context),
            child: Text(_tr('Cancel')),
          ),
          FilledButton(
            onPressed: _sending ? null : _send,
            child: _sending
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(_tr('Send Reminder')),
          ),
        ],
      ),
    );
  }
}
