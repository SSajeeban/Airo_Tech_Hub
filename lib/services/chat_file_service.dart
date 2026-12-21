import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

const int kMaxChatFileBytes = 2 * 1024 * 1024;
const int _chunkSize = 700 * 1024;

CollectionReference<Map<String, dynamic>> _msgs(List<String> pair) =>
    FirebaseFirestore.instance
        .collection('chats')
        .doc('${pair[0]}__${pair[1]}')
        .collection('messages');

List<String> _pairWith(String other) {
  final me = FirebaseAuth.instance.currentUser?.email?.toLowerCase();
  if (me == null) throw Exception('Not signed in.');
  return [me, other.trim().toLowerCase()]..sort();
}

/// Saves the message and its file chunks together.
Future<void> sendChatFile({
  required String otherEmail,
  required String senderName,
  required String fileName,
  required Uint8List bytes,
  required String fileType,
  String? replyTo,
}) async {
  if (bytes.length > kMaxChatFileBytes) {
    throw Exception('File is larger than 2 MB.');
  }
  final me = FirebaseAuth.instance.currentUser!.email!.toLowerCase();
  final pair = _pairWith(otherEmail);
  final msg = _msgs(pair).doc();
  final batch = FirebaseFirestore.instance.batch();
  batch.set(msg, {
    'participants': pair,
    'senderEmail': me,
    'senderName': senderName,
    'text': fileName,
    'sentAt': DateTime.now().toUtc().toIso8601String(),
    'replyTo': replyTo,
    'fileType': fileType,
    'fileName': fileName,
    'fileSize': bytes.length,
  });
  for (var i = 0; i * _chunkSize < bytes.length; i++) {
    final start = i * _chunkSize;
    final end = min(start + _chunkSize, bytes.length);
    batch.set(msg.collection('chunks').doc('$i'), {
      'participants': pair,
      'index': i,
      'data': Blob(Uint8List.sublistView(bytes, start, end)),
    });
  }
  await batch.commit();
}

/// Joins the chunks of one file message.
Future<Uint8List> loadChatFile({
  required String otherEmail,
  required String messageId,
}) async {
  final pair = _pairWith(otherEmail);
  final me = FirebaseAuth.instance.currentUser!.email!.toLowerCase();
  final snap = await _msgs(pair)
      .doc(messageId)
      .collection('chunks')
      .where('participants', arrayContains: me)
      .get();
  final docs = snap.docs.toList()
    ..sort((a, b) => (a['index'] as int).compareTo(b['index'] as int));
  final out = BytesBuilder();
  for (final d in docs) {
    out.add((d['data'] as Blob).bytes);
  }
  return out.takeBytes();
}