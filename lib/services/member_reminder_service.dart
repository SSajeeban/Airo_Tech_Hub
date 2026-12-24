import 'package:cloud_firestore/cloud_firestore.dart';

class MemberReminder {
  final String id;
  final String teacherEmail;
  final String teacherName;
  final String studentEmail;
  final String type;
  final String message;
  final String duration;
  final DateTime? createdAt;

  const MemberReminder({
    required this.id,
    required this.teacherEmail,
    required this.teacherName,
    required this.studentEmail,
    required this.type,
    required this.message,
    required this.duration,
    required this.createdAt,
  });

  factory MemberReminder.fromDocument(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? {};

    return MemberReminder(
      id: doc.id,
      teacherEmail: data['teacherEmail'] as String? ?? '',
      teacherName: data['teacherName'] as String? ?? '',
      studentEmail: data['studentEmail'] as String? ?? '',
      type: data['type'] as String? ?? 'Other',
      message: data['message'] as String? ?? '',
      duration: data['duration'] as String? ?? '24h',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  DateTime? get expiresAt {
    if (duration == 'permanent') return null;

    return createdAt?.add(const Duration(hours: 24));
  }

  bool get isActive {
    if (createdAt == null) return false;

    if (duration == 'permanent') return true;

    return expiresAt?.isAfter(DateTime.now()) ?? false;
  }
}

class MemberReminderService {
  static final _db = FirebaseFirestore.instance;

  static CollectionReference<Map<String, dynamic>> get _collection =>
      _db.collection('memberReminders');

  static Future<void> send({
    required String teacherEmail,
    required String teacherName,
    required String studentEmail,
    required String type,
    required String message,
    required String duration,
  }) async {
    final text = message.trim();

    if (text.isEmpty || text.length > 1000) {
      throw ArgumentError('Enter a valid reminder message.');
    }

    if (!['Payment', 'Class', 'Other'].contains(type)) {
      throw ArgumentError('Invalid reminder type.');
    }

    if (!['24h', 'permanent'].contains(duration)) {
      throw ArgumentError('Invalid reminder duration.');
    }

    await _collection.add({
      'teacherEmail': teacherEmail.trim().toLowerCase(),
      'teacherName': teacherName.trim(),
      'studentEmail': studentEmail.trim().toLowerCase(),
      'type': type,
      'message': text,
      'duration': duration,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  static Stream<List<MemberReminder>> watchMember(String studentEmail) {
    return _collection
        .where('studentEmail', isEqualTo: studentEmail.trim().toLowerCase())
        .snapshots()
        .map((snapshot) {
          final reminders = snapshot.docs
              .map(MemberReminder.fromDocument)
              .toList();

          reminders.sort(
            (a, b) => (b.createdAt?.millisecondsSinceEpoch ?? 0).compareTo(
              a.createdAt?.millisecondsSinceEpoch ?? 0,
            ),
          );

          return reminders;
        });
  }

  static Stream<List<MemberReminder>> watchTeacher(String teacherEmail) {
    return _collection
        .where('teacherEmail', isEqualTo: teacherEmail.trim().toLowerCase())
        .snapshots()
        .map(
          (snapshot) => snapshot.docs.map(MemberReminder.fromDocument).toList(),
        );
  }

  static Future<void> update({
    required String reminderId,
    required String type,
    required String message,
    required String duration,
  }) async {
    final text = message.trim();

    if (text.isEmpty || text.length > 1000) {
      throw ArgumentError('Enter a valid reminder message.');
    }

    if (!['Payment', 'Class', 'Other'].contains(type)) {
      throw ArgumentError('Invalid reminder type.');
    }

    if (!['24h', 'permanent'].contains(duration)) {
      throw ArgumentError('Invalid reminder duration.');
    }

    await _collection.doc(reminderId).update({
      'type': type,
      'message': text,
      'duration': duration,
    });
  }

  static Future<void> remove(String reminderId) {
    return _collection.doc(reminderId).delete();
  }
}
