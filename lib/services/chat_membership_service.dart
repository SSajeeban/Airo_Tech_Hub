import 'package:cloud_firestore/cloud_firestore.dart';

import 'firebase_identity_service.dart';

class ChatMembershipService {
  static Future<bool> checkAccess({
    required String otherEmail,
    required bool isAdmin,
  }) async {
    try {
      final me = await FirebaseIdentityService.currentEmail();
      final other = otherEmail.trim().toLowerCase();

      if (me == null || other.isEmpty || me == other) {
        return false;
      }

      final studentEmail = isAdmin ? other : me;
      final teacherEmail = isAdmin ? me : other;

      final snapshot = await FirebaseFirestore.instance
          .collection('requests')
          .doc('${studentEmail}__$teacherEmail')
          .get(const GetOptions(source: Source.server));

      final data = snapshot.data();

      return !snapshot.metadata.isFromCache &&
          !snapshot.metadata.hasPendingWrites &&
          snapshot.exists &&
          data?['studentEmail'] == studentEmail &&
          data?['teacherEmail'] == teacherEmail &&
          data?['status'] == 'accepted';
    } catch (_) {
      return false;
    }
  }

  static Stream<bool> watchAccess({
    required String otherEmail,
    required bool isAdmin,
  }) async* {
    final me = await FirebaseIdentityService.currentEmail();
    final other = otherEmail.trim().toLowerCase();

    if (me == null || other.isEmpty || me == other) {
      yield false;
      return;
    }

    final studentEmail = isAdmin ? other : me;
    final teacherEmail = isAdmin ? me : other;

    yield* FirebaseFirestore.instance
        .collection('requests')
        .doc('${studentEmail}__$teacherEmail')
        .snapshots(includeMetadataChanges: true)
        .map((snapshot) {
          final data = snapshot.data();

          return !snapshot.metadata.isFromCache &&
              !snapshot.metadata.hasPendingWrites &&
              snapshot.exists &&
              data?['studentEmail'] == studentEmail &&
              data?['teacherEmail'] == teacherEmail &&
              data?['status'] == 'accepted';
        })
        .distinct();
  }
}
