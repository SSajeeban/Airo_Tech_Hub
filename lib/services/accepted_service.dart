import "package:cloud_firestore/cloud_firestore.dart";
import "package:firebase_auth/firebase_auth.dart";
import "../mock_data.dart";
import "member_service.dart";

Future<List<Group>> loadAcceptedTeachers() async {
  final me = FirebaseAuth.instance.currentUser?.email?.toLowerCase();
  if (me == null) return [];
  final snap = await FirebaseFirestore.instance.collection("requests").where("studentEmail", isEqualTo: me).get();
  return [
    for (final r in snap.docs)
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
