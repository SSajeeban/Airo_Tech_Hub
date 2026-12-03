import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../admin/models/app_models.dart';

CollectionReference<Map<String, dynamic>> get _meetings =>
    FirebaseFirestore.instance.collection('meetings');

/// Saves a meeting for the signed in teacher.
Future<void> saveMeeting(MeetingModel m) async {
  final me = FirebaseAuth.instance.currentUser?.email?.toLowerCase();
  if (me == null) throw Exception('Not signed in.');
  await _meetings.doc('${me}__${m.id}').set({
    'teacherEmail': me,
    'id': m.id,
    'title': m.title,
    'groupName': m.groupName,
    'scheduledTime': m.scheduledTime.toIso8601String(),
    'durationMinutes': m.durationMinutes,
    'meetingUrl': m.meetingUrl,
    'isLive': m.isLive,
  });
}

/// Live list of one teacher's meetings, newest first.
Stream<List<MeetingModel>> watchTeacherMeetings(String teacherEmail) {
  return _meetings
      .where('teacherEmail', isEqualTo: teacherEmail)
      .snapshots()
      .map((snap) {
        final list = [
          for (final d in snap.docs) MeetingModel.fromJson(d.data()),
        ];
        list.sort((a, b) => b.scheduledTime.compareTo(a.scheduledTime));
        return list;
      });
}

/// Live list of meetings from several teachers.
/// Upcoming meetings first (soonest first), then past ones (latest first).
Stream<List<MeetingModel>> watchMeetingsForTeachers(List<String> emails) {
  if (emails.isEmpty) return Stream.value(<MeetingModel>[]);
  return _meetings
      .where('teacherEmail', whereIn: emails.take(30).toList())
      .snapshots()
      .map((snap) {
        final all = [
          for (final d in snap.docs) MeetingModel.fromJson(d.data()),
        ];
        final now = DateTime.now();
        final upcoming = all.where((m) => !m.scheduledTime.isBefore(now)).toList()
          ..sort((a, b) => a.scheduledTime.compareTo(b.scheduledTime));
        final past = all.where((m) => m.scheduledTime.isBefore(now)).toList()
          ..sort((a, b) => b.scheduledTime.compareTo(a.scheduledTime));
        return [...upcoming, ...past];
      });
}
