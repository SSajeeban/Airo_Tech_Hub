import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../admin/models/app_models.dart';
import '../app_settings.dart';
import '../mock_data.dart';
import 'accepted_service.dart';
import 'member_service.dart';

CollectionReference<Map<String, dynamic>> get _notices =>
    FirebaseFirestore.instance.collection('notices');

String? _me() {
  if (Firebase.apps.isEmpty) return null;
  return FirebaseAuth.instance.currentUser?.email?.toLowerCase();
}

/// Saves a notice for the signed in teacher.
Future<void> saveNotice(NoticeModel n) async {
  final me = _me();
  if (me == null) throw Exception('Not signed in.');
  await _notices.doc(n.id).set({
    'teacherEmail': me,
    'title': n.title,
    'titleTa': n.titleTa,
    'titleSi': n.titleSi,
    'content': n.content,
    'contentTa': n.contentTa,
    'contentSi': n.contentSi,
    'isPinned': n.isPinned,
    'publishedAt': n.publishedAt.toUtc().toIso8601String(),
    'author': n.author,
    'audience': n.audience,
    'expiresAt': n.expiresAt?.toUtc().toIso8601String(),
  });
}

Future<void> deleteNotice(String id) => _notices.doc(id).delete();

/// Pins or unpins one notice.
Future<void> setNoticePinned(String id, bool pinned) =>
    _notices.doc(id).update({'isPinned': pinned});

/// Live notices of one teacher that have not expired.
Stream<List<NoticeModel>> watchTeacherNotices(String teacherEmail) {
  return _notices
      .where('teacherEmail', isEqualTo: teacherEmail)
      .snapshots()
      .map((snap) {
        final now = DateTime.now();
        return [
            for (final d in snap.docs)
              NoticeModel.fromJson({...d.data(), 'id': d.id}),
          ].where((n) => n.expiresAt?.isAfter(now) ?? true).toList()
          ..sort((a, b) {
            if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
            return b.publishedAt.compareTo(a.publishedAt);
          });
      });
}

/// Live notices of the signed in teacher.
Stream<List<NoticeModel>> watchMyNotices() {
  final me = _me();
  if (me == null) return Stream.value(<NoticeModel>[]);
  return watchTeacherNotices(me);
}

/// Notices from every teacher who accepted the signed in member.
class MemberNoticeStore extends ChangeNotifier {
  final Map<String, List<NoticeModel>> _byTeacher = {};
  final List<StreamSubscription<List<NoticeModel>>> _subs = [];
  bool _disposed = false;

  Future<void> start() async {
    if (_me() == null) return;
    try {
      for (final teacher in await loadAcceptedTeachers()) {
        if (_disposed) return;
        final email = teacher.teacherEmail.toLowerCase();
        _subs.add(
          watchTeacherNotices(email).listen((list) {
            _byTeacher[email] = list;
            notifyListeners();
          }, onError: (Object e) => debugPrint('Notices: $e')),
        );
      }
    } catch (e) {
      debugPrint('Notices: $e');
    }
  }

  /// Live notices in the current language. Sample data is used only when
  /// Firebase is not running, as in widget tests.
  List<Notice> forGroup(int groupId) {
    if (Firebase.apps.isEmpty) {
      return MockDb.notices.where((n) => n.groupId == groupId).toList();
    }
    final all = [for (final list in _byTeacher.values) ...list]
      ..sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
    String pick(String english, String tamil, String sinhala) {
      final settings = AppSettings.instance;
      if (settings.isTamil && tamil.isNotEmpty) return tamil;
      if (settings.isSinhala && sinhala.isNotEmpty) return sinhala;
      return english.isNotEmpty ? english : tamil;
    }

    return [
      for (final n in all)
        Notice(
          id: memberIdFor(n.id),
          groupId: groupId,
          title: pick(n.title, n.titleTa, n.titleSi),
          body: pick(n.content, n.contentTa, n.contentSi),
        ),
    ];
  }

  @override
  void dispose() {
    _disposed = true;
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}
