import "package:cloud_firestore/cloud_firestore.dart";
import "package:firebase_auth/firebase_auth.dart";
import "package:material_ui/material_ui.dart";

class RequestsScreen extends StatelessWidget {
  const RequestsScreen({super.key});

  Future<void> _accept(DocumentSnapshot<Map<String, dynamic>> d) async {
    final data = d.data()!;
    final batch = FirebaseFirestore.instance.batch();
    batch.update(d.reference, {"status": "accepted"});
    batch.set(FirebaseFirestore.instance.collection("members").doc(data["studentEmail"] as String), {"teacherIds": FieldValue.arrayUnion([data["teacherEmail"]])}, SetOptions(merge: true));
    await batch.commit();
  }

  Future<void> _reject(DocumentSnapshot<Map<String, dynamic>> d) => d.reference.update({"status": "rejected"});

  @override
  Widget build(BuildContext context) {
    final me = FirebaseAuth.instance.currentUser?.email?.toLowerCase() ?? "";
    return Scaffold(
      appBar: AppBar(title: const Text("Requests")),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance.collection("requests").where("teacherEmail", isEqualTo: me).snapshots(),
        builder: (context, snap) {
          if (snap.hasError) return const Center(child: Text("Could not load requests."));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snap.data!.docs.toList();
          docs.sort((a, b) => (a.data()["status"] == "pending" ? 0 : 1).compareTo(b.data()["status"] == "pending" ? 0 : 1));
          if (docs.isEmpty) return const Center(child: Text("No requests yet."));
          return ListView(
            children: [
              for (final d in docs)
                ListTile(
                  title: Text(d.data()["studentEmail"] as String? ?? ""),
                  subtitle: Text("${d.data()["subject"] ?? ""} - ${d.data()["status"] ?? ""}"),
                  trailing: d.data()["status"] == "pending"
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(icon: const Icon(Icons.close), onPressed: () => _reject(d)),
                            IconButton(icon: const Icon(Icons.check), onPressed: () => _accept(d)),
                          ],
                        )
                      : null,
                ),
            ],
          );
        },
      ),
    );
  }
}
