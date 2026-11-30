import "package:cloud_firestore/cloud_firestore.dart";
import "package:firebase_auth/firebase_auth.dart";
import "../admin/models/app_models.dart";

Future<void> saveGroup(GroupModel g) async {
  final me = FirebaseAuth.instance.currentUser?.email?.toLowerCase();
  if (me == null) throw Exception("Not signed in.");
  await FirebaseFirestore.instance.collection("groups").doc(g.id).set({
    "teacherEmail": me,
    "name": g.name,
    "code": g.code,
    "description": g.description,
    "memberCount": g.memberCount,
    "schedule": g.schedule,
    "createdAt": g.createdAt.toIso8601String(),
    "customFields": g.customFields,
  });
}

Stream<List<GroupModel>> watchMyGroups() {
  final me = FirebaseAuth.instance.currentUser?.email?.toLowerCase();
  return FirebaseFirestore.instance.collection("groups").where("teacherEmail", isEqualTo: me).snapshots().map((snap) {
    final list = [
      for (final d in snap.docs) GroupModel.fromJson({...d.data(), "id": d.id}),
    ];
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  });
}
