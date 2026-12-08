import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../quiz_model.dart';
import 'quiz_service.dart';

class QuizNotification {
  final QuizModel quiz;
  final bool reminder;

  const QuizNotification({required this.quiz, this.reminder = false});

  String get id => '${quiz.id}_${reminder ? 'reminder' : 'published'}';
}

class QuizNotificationService extends ChangeNotifier {
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
  _requestsSubscription;

  final _subscriptions = <String, StreamSubscription<List<QuizModel>>>{};

  final _subjects = <String, Set<String>>{};
  final _quizzes = <String, List<QuizModel>>{};
  final _generations = <String, int>{};
  final _seen = <String>{};

  SharedPreferences? _preferences;
  String? _storageKey;

  bool _disposed = false;
  bool _started = false;

  Future<void> start() async {
    if (_started || _disposed || Firebase.apps.isEmpty) {
      return;
    }

    _started = true;

    try {
      final user = FirebaseAuth.instance.currentUser;
      final email = user?.email?.trim().toLowerCase();

      if (user == null ||
          !user.emailVerified ||
          email == null ||
          email.isEmpty) {
        return;
      }

      final preferences = await SharedPreferences.getInstance();

      if (_disposed) return;

      _preferences = preferences;
      _storageKey = 'quiz_notifications_seen_${user.uid}';

      _seen.addAll(preferences.getStringList(_storageKey!) ?? []);

      _requestsSubscription = FirebaseFirestore.instance
          .collection('requests')
          .where('studentEmail', isEqualTo: email)
          .snapshots()
          .listen(
            _updateTeachers,
            onError: (Object error) {
              if (_disposed) return;

              _clearTeachers();

              debugPrint('Quiz connection error: $error');

              notifyListeners();
            },
          );
    } catch (error) {
      debugPrint('Quiz notification startup failed: $error');
    }
  }

  void _clearTeachers() {
    for (final email in _subscriptions.keys.toList()) {
      _removeTeacher(email);
    }

    _subjects.clear();
    _quizzes.clear();
  }

  void _removeTeacher(String email) {
    _generations[email] = (_generations[email] ?? 0) + 1;

    final subscription = _subscriptions.remove(email);

    if (subscription != null) {
      unawaited(subscription.cancel());
    }

    _quizzes.remove(email);
  }

  void _updateTeachers(QuerySnapshot<Map<String, dynamic>> snapshot) {
    if (_disposed) return;

    final next = <String, Set<String>>{};

    for (final doc in snapshot.docs) {
      final data = doc.data();

      if (data['status'] != 'accepted') continue;

      final email = (data['teacherEmail'] as String? ?? '')
          .trim()
          .toLowerCase();

      final subject = (data['subject'] as String? ?? '').trim().toLowerCase();

      if (email.isEmpty || subject.isEmpty) continue;

      next.putIfAbsent(email, () => <String>{}).add(subject);
    }

    for (final email in _subscriptions.keys.toList()) {
      if (!next.containsKey(email)) {
        _removeTeacher(email);
      }
    }

    _subjects
      ..clear()
      ..addAll(next);

    for (final email in next.keys) {
      if (_subscriptions.containsKey(email)) continue;

      final generation = (_generations[email] ?? 0) + 1;

      _generations[email] = generation;

      _subscriptions[email] = QuizService.instance
          .watchTeacherQuizzes(email)
          .listen(
            (quizzes) {
              if (_disposed ||
                  _generations[email] != generation ||
                  !_subjects.containsKey(email)) {
                return;
              }

              _quizzes[email] = quizzes;

              notifyListeners();
            },
            onError: (Object error) {
              if (_disposed || _generations[email] != generation) {
                return;
              }

              _quizzes.remove(email);

              debugPrint('Quiz notification error: $error');

              notifyListeners();
            },
          );
    }

    notifyListeners();
  }

  List<QuizNotification> get notifications {
    final now = DateTime.now();

    final tomorrow = DateTime(now.year, now.month, now.day + 1);

    final result = <QuizNotification>[];

    for (final entry in _quizzes.entries) {
      final subjects = _subjects[entry.key];

      if (subjects == null) continue;

      for (final quiz in entry.value) {
        if (!subjects.contains(quiz.subject.trim().toLowerCase())) {
          continue;
        }

        if (!quiz.endTime.isAfter(now)) continue;

        result.add(QuizNotification(quiz: quiz));

        // Sudden quizzes never receive advance reminders.
        if (quiz.isSudden) continue;

        final start = quiz.startTime.toLocal();

        final isTomorrow =
            start.year == tomorrow.year &&
            start.month == tomorrow.month &&
            start.day == tomorrow.day;

        final reminderDay = DateTime(start.year, start.month, start.day - 1);

        if (isTomorrow && quiz.publishedAt.toLocal().isBefore(reminderDay)) {
          result.add(QuizNotification(quiz: quiz, reminder: true));
        }
      }
    }

    result.sort((a, b) {
      if (a.quiz.isSudden != b.quiz.isSudden) {
        return a.quiz.isSudden ? -1 : 1;
      }

      return a.quiz.startTime.compareTo(b.quiz.startTime);
    });

    return result;
  }

  int get unreadCount =>
      notifications.where((item) => !_seen.contains(item.id)).length;

  bool isUnread(QuizNotification item) => !_seen.contains(item.id);

  Future<void> markSeen(Iterable<QuizNotification> items) async {
    if (_disposed) return;

    _seen.addAll(items.map((item) => item.id));

    notifyListeners();

    final key = _storageKey;

    if (key == null) return;

    try {
      await _preferences?.setStringList(key, _seen.toList());
    } catch (error) {
      debugPrint('Quiz read state save failed: $error');
    }
  }

  @override
  void dispose() {
    _disposed = true;

    final requests = _requestsSubscription;

    if (requests != null) {
      unawaited(requests.cancel());
    }

    _clearTeachers();

    super.dispose();
  }
}
