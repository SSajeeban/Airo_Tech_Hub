import "package:cloud_firestore/cloud_firestore.dart";

import "../mock_data.dart";
import "member_service.dart";
import "firebase_identity_service.dart";

List<Group> _acceptedGroups(QuerySnapshot<Map<String, dynamic>> snapshot) {
  return [
    for (final r in snapshot.docs)
      if (r.data()["status"] == "accepted")
        Group(
          id: memberIdFor(r.data()["teacherEmail"] as String),
          name: r.data()["subject"] as String? ?? "",
          teacher: r.data()["teacherName"] as String? ?? "",
          code: "",
          teacherEmail: r.data()["teacherEmail"] as String,
        ),
  ];
}

Future<List<Group>> loadAcceptedTeachers() async {
  final me = await FirebaseIdentityService.currentEmail();

  if (me == null) return [];

  final snapshot = await FirebaseFirestore.instance
      .collection("requests")
      .where("studentEmail", isEqualTo: me)
      .get();

  return _acceptedGroups(snapshot);
}

Stream<List<Group>> watchAcceptedTeachers() async* {
  final me = await FirebaseIdentityService.currentEmail();

  if (me == null) {
    yield <Group>[];
    return;
  }

  yield* FirebaseFirestore.instance
      .collection("requests")
      .where("studentEmail", isEqualTo: me)
      .snapshots()
      .map(_acceptedGroups);
}
