import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

/// One chat message stored in Firestore.
class FbChatMessage {
  final String id;
  final String senderEmail;
  final String senderName;
  final String text;
  final String? fileName;
  final String? fileType;
  final DateTime sentAt;
  final String? replyTo;
  final DateTime? deliveredAt;
  final DateTime? readAt;

  const FbChatMessage({
    required this.id,
    required this.senderEmail,
    required this.senderName,
    required this.text,
    required this.sentAt,
    this.fileName,
    this.fileType,
    this.replyTo,
    this.deliveredAt,
    this.readAt,
  });
}

String? _me() {
  if (Firebase.apps.isEmpty) return null;
  return FirebaseAuth.instance.currentUser?.email?.toLowerCase();
}

List<String> _pair(String me, String other) =>
    [me, other.trim().toLowerCase()]..sort();

CollectionReference<Map<String, dynamic>> _messages(List<String> pair) =>
    FirebaseFirestore.instance
        .collection('chats')
        .doc('${pair[0]}__${pair[1]}')
        .collection('messages');

/// Sends a text message to [otherEmail].
Future<void> sendChatText({
  required String otherEmail,
  required String senderName,
  required String text,
  String? replyTo,
}) async {
  final me = _me();
  if (me == null) throw Exception('Not signed in.');
  final pair = _pair(me, otherEmail);
  await _messages(pair).add({
    'participants': pair,
    'senderEmail': me,
    'senderName': senderName,
    'text': text,
    'sentAt': DateTime.now().toUtc().toIso8601String(),
    'replyTo': replyTo,
  });
}

/// Live list of messages between the signed in user and [otherEmail].
Stream<List<FbChatMessage>> watchChat(String otherEmail) {
  final me = _me();
  if (me == null) return Stream.value(<FbChatMessage>[]);
  final pair = _pair(me, otherEmail);
  return _messages(pair)
      .where('participants', arrayContains: me)
      .snapshots()
      .map((snap) {
        final list = [
          for (final d in snap.docs)
            FbChatMessage(
              id: d.id,
              senderEmail: (d.data()['senderEmail'] as String? ?? '')
                  .toLowerCase(),
              senderName: d.data()['senderName'] as String? ?? '',
              text: d.data()['text'] as String? ?? '',
              sentAt:
                  DateTime.tryParse(d.data()['sentAt'] as String? ?? '')
                      ?.toLocal() ??
                  DateTime.now(),
              fileName: d.data()['fileName'] as String?,
              fileType: d.data()['fileType'] as String?,
              replyTo: d.data()['replyTo'] as String?,
              deliveredAt: _parseTs(d.data()['deliveredAt']),
              readAt: _parseTs(d.data()['readAt']),
            ),
        ];
        list.sort((a, b) => a.sentAt.compareTo(b.sentAt));
        return list;
      });
}

/// A person the signed in teacher can chat with.
class ChatPerson {
  final String email;
  final String name;

  const ChatPerson({required this.email, required this.name});
}

/// Students the signed in teacher has accepted.
Future<List<ChatPerson>> loadMyStudents() async {
  final me = _me();
  if (me == null) return [];
  final snap = await FirebaseFirestore.instance
      .collection('requests')
      .where('teacherEmail', isEqualTo: me)
      .get();
  final seen = <String>{};
  final out = <ChatPerson>[];
  for (final r in snap.docs) {
    final data = r.data();
    if (data['status'] != 'accepted') continue;
    final email = (data['studentEmail'] as String? ?? '').toLowerCase();
    if (email.isEmpty || !seen.add(email)) continue;
    final name = data['studentName'] as String? ?? '';
    out.add(
      ChatPerson(
        email: email,
        name: name.isEmpty ? email.split('@').first : name,
      ),
    );
  }
  out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return out;
}

DateTime? _parseTs(Object? v) {
  if (v is Timestamp) return v.toDate();
  if (v is String) return DateTime.tryParse(v)?.toLocal();
  return null;
}

/// Marks messages from [otherEmail] as delivered, or as read when [read] is true.
Future<void> markChatSeen(
  String otherEmail,
  List<String> ids, {
  required bool read,
}) async {
  final me = _me();
  if (me == null || ids.isEmpty) return;
  final pair = _pair(me, otherEmail);
  final now = DateTime.now().toUtc().toIso8601String();
  final batch = FirebaseFirestore.instance.batch();
  for (final id in ids) {
    batch.update(_messages(pair).doc(id), {
      if (read) 'readAt': now else 'deliveredAt': now,
    });
  }
  await batch.commit();
}
