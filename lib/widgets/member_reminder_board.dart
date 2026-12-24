import '../app_settings.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import '../services/firebase_identity_service.dart';
import '../services/member_reminder_service.dart';

String _reminderText(String en, String ta, String si) {
  if (AppSettings.instance.isTamil) return ta;
  if (AppSettings.instance.isSinhala) return si;
  return en;
}

String _reminderTitle(String type) {
  return switch (type) {
    'Payment' => _reminderText(
      'Payment Reminder',
      'கட்டண நினைவூட்டல்',
      'ගෙවීම් සිහිකැඳවීම',
    ),
    'Class' => _reminderText(
      'Class Reminder',
      'வகுப்பு நினைவூட்டல்',
      'පන්ති සිහිකැඳවීම',
    ),
    _ => _reminderText('Other Reminder', 'பிற நினைவூட்டல்', 'වෙනත් සිහිකැඳවීම'),
  };
}

String _reminderSender(String name) {
  final label = _reminderText('From', 'அனுப்பியவர்', 'එවූ අය');
  return '$label: $name';
}

String _reminderDuration(String duration) {
  return duration == 'permanent'
      ? _reminderText(
          'Until removed by Admin',
          'நிர்வாகி நீக்கும் வரை',
          'පරිපාලක ඉවත් කරන තෙක්',
        )
      : _reminderText(
          'Expires 24 hours after sending',
          'அனுப்பிய 24 மணிநேரத்தில் காலாவதியாகும்',
          'යැවීමෙන් පැය 24කට පසු කල් ඉකුත් වේ',
        );
}

class MemberReminderBoard extends StatefulWidget {
  const MemberReminderBoard({super.key});

  @override
  State<MemberReminderBoard> createState() => _MemberReminderBoardState();
}

class _MemberReminderBoardState extends State<MemberReminderBoard> {
  StreamSubscription<List<MemberReminder>>? _subscription;

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
  _membershipSubscription;

  StreamSubscription<User?>? _authSubscription;

  Timer? _timer;

  List<MemberReminder> _reminders = [];
  Map<String, DateTime> _acceptedTeachers = {};
  final Set<String> _shown = {};
  String? _acknowledgementKey;

  bool _dialogOpen = false;
  DialogRoute<void>? _reminderRoute;
  String? _openReminderId;

  void _closeInactivePopup() {
    final route = _reminderRoute;
    final id = _openReminderId;

    if (route == null || id == null) return;

    if (_active.any((item) => item.id == id)) return;

    final navigator = route.navigator;

    if (navigator != null && route.isActive) {
      navigator.removeRoute(route);
    }
  }

  bool _scheduled = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();

    if (Firebase.apps.isEmpty) return;

    _authSubscription = FirebaseAuth.instance.authStateChanges().listen(
      (_) => unawaited(_start()),
    );

    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_reminders.isNotEmpty) {
        setState(() {});
        _schedulePopup();
      }
    });
  }

  Future<void> _start() async {
    final generation = ++_generation;

    if (!mounted) return;

    setState(() {
      _reminders = [];
      _acceptedTeachers = {};
      _shown.clear();
      _acknowledgementKey = null;
    });

    _closeInactivePopup();

    await _subscription?.cancel();
    await _membershipSubscription?.cancel();

    if (!mounted || generation != _generation) return;

    try {
      final email = await FirebaseIdentityService.currentEmail();

      if (!mounted || generation != _generation || email == null) {
        return;
      }

      final prefs = await SharedPreferences.getInstance();

      if (!mounted || generation != _generation) return;

      _acknowledgementKey = 'airo_seen_reminders_${Uri.encodeComponent(email)}';

      _shown.addAll(prefs.getStringList(_acknowledgementKey!) ?? []);

      _membershipSubscription = FirebaseFirestore.instance
          .collection('requests')
          .where('studentEmail', isEqualTo: email)
          .snapshots()
          .listen(
            (snapshot) {
              if (!mounted || generation != _generation) return;

              setState(() {
                _acceptedTeachers = <String, DateTime>{
                  for (final doc in snapshot.docs)
                    if (doc.data()['status'] == 'accepted' &&
                        doc.data()['teacherEmail'] is String &&
                        doc.data()['createdAt'] is Timestamp)
                      (doc.data()['teacherEmail'] as String)
                          .trim()
                          .toLowerCase(): (doc.data()['createdAt'] as Timestamp)
                          .toDate(),
                };
              });

              _schedulePopup();
            },
            onError: (Object error) {
              if (!mounted || generation != _generation) return;
              setState(() => _acceptedTeachers = {});
              _closeInactivePopup();
              debugPrint('Reminder membership: $error');
            },
          );

      _subscription = MemberReminderService.watchMember(email).listen(
        (items) {
          if (!mounted || generation != _generation) return;

          setState(() => _reminders = items);

          _schedulePopup();
        },
        onError: (Object error) {
          if (!mounted || generation != _generation) return;
          setState(() => _reminders = []);
          _closeInactivePopup();
          debugPrint('Member reminders: $error');
        },
      );
    } catch (error) {
      debugPrint('Reminder initialization: $error');
    }
  }

  List<MemberReminder> get _active => _reminders.where((item) {
    final joinedAt = _acceptedTeachers[item.teacherEmail.trim().toLowerCase()];

    final createdAt = item.createdAt;

    if (!item.isActive || joinedAt == null || createdAt == null) {
      return false;
    }

    return !createdAt.isBefore(joinedAt);
  }).toList();

  void _schedulePopup() {
    if (!mounted) return;

    _closeInactivePopup();

    if (_dialogOpen || _scheduled) return;

    if (!_active.any((item) => !_shown.contains(item.id))) {
      return;
    }

    _scheduled = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;

      if (mounted) {
        unawaited(_showNext());
      }
    });
  }

  Future<void> _showNext() async {
    if (!mounted || _dialogOpen) return;

    if (ModalRoute.of(context)?.isCurrent != true) return;

    final pending = _active.where((item) => !_shown.contains(item.id)).toList();

    if (pending.isEmpty) return;

    final item = pending.first;

    _dialogOpen = true;
    _openReminderId = item.id;

    final generation = _generation;

    if (!mounted ||
        generation != _generation ||
        ModalRoute.of(context)?.isCurrent != true ||
        !_active.any((reminder) => reminder.id == item.id)) {
      _dialogOpen = false;
      _openReminderId = null;
      return;
    }
    try {
      final route = DialogRoute<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(
            Icons.notifications_active_outlined,
            color: Color(0xFF1B9A85),
            size: 32,
          ),
          title: Text(_reminderTitle(item.type)),
          content: SizedBox(
            width: 300,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _reminderSender(item.teacherName),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  Text(item.message),
                ],
              ),
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(_reminderText('OK', 'சரி', 'හරි')),
            ),
          ],
        ),
      );
      _reminderRoute = route;
      final popup = Navigator.of(context, rootNavigator: true).push(route);

      _shown.add(item.id);

      final key = _acknowledgementKey;

      if (key != null) {
        try {
          final prefs = await SharedPreferences.getInstance();
          final saved = prefs.getStringList(key) ?? [];

          await prefs.setStringList(key, {...saved, item.id}.toList());
        } catch (error) {
          debugPrint('Reminder acknowledgement: $error');
        }
      }

      await popup;
    } finally {
      _reminderRoute = null;
      _openReminderId = null;
      _dialogOpen = false;

      if (mounted) {
        _schedulePopup();
      }
    }
  }

  @override
  void dispose() {
    final route = _reminderRoute;

    if (route != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final navigator = route.navigator;

        if (navigator != null && route.isActive) {
          navigator.removeRoute(route);
        }
      });
    }

    _generation++;
    _timer?.cancel();
    _subscription?.cancel();
    _membershipSubscription?.cancel();
    _authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = _active;

    if (items.isEmpty) {
      return const SizedBox.shrink();
    }

    final colors = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in items)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            color: colors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: colors.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.notifications_active_outlined,
                    color: Color(0xFFD97706),
                    size: 24,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _reminderTitle(item.type),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _reminderSender(item.teacherName),
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(item.message),
                        const SizedBox(height: 8),
                        Text(
                          _reminderDuration(item.duration),
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
