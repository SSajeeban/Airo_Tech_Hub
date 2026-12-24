import "package:cloud_firestore/cloud_firestore.dart";
import "package:firebase_auth/firebase_auth.dart";
import "package:material_ui/material_ui.dart";

class FindTeachersScreen extends StatefulWidget {
  const FindTeachersScreen({super.key});

  @override
  State<FindTeachersScreen> createState() => _FindTeachersScreenState();
}

class _FindTeachersScreenState extends State<FindTeachersScreen> {
  final _search = TextEditingController();
  late final _teachers = _load();
  String _query = "";
  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _load() async {
    final db = FirebaseFirestore.instance;
    final me = FirebaseAuth.instance.currentUser?.email?.toLowerCase();
    final mine = await db
        .collection("requests")
        .where("studentEmail", isEqualTo: me)
        .get();
    final hidden = mine.docs
        .where((r) => r.data()["status"] == "accepted")
        .map((r) => r.data()["teacherEmail"])
        .toSet();
    final all = await db.collection("admins").get();
    return all.docs.where((d) => !hidden.contains(d.id)).toList();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Find teachers")),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _search,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: "Search by subject or name",
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child:
                FutureBuilder<
                  List<QueryDocumentSnapshot<Map<String, dynamic>>>
                >(
                  future: _teachers,
                  builder: (context, snap) {
                    if (snap.hasError) {
                      return const Center(
                        child: Text("Could not load teachers."),
                      );
                    }
                    if (!snap.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final docs = snap.data!.where((d) {
                      final name = (d.data()["name"] as String? ?? "")
                          .toLowerCase();
                      final subject = (d.data()["subject"] as String? ?? "")
                          .toLowerCase();
                      return name.contains(_query) || subject.contains(_query);
                    }).toList();
                    if (docs.isEmpty) {
                      return const Center(child: Text("No teachers found."));
                    }
                    return ListView(
                      children: [
                        for (final d in docs)
                          ListTile(
                            title: Text(d.data()["name"] as String? ?? d.id),
                            subtitle: Text(
                              d.data()["subject"] as String? ?? "",
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => TeacherDetailScreen(
                                  email: d.id,
                                  name: d.data()["name"] as String? ?? d.id,
                                  subject: d.data()["subject"] as String? ?? "",
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
          ),
        ],
      ),
    );
  }
}

class TeacherDetailScreen extends StatelessWidget {
  final String email;
  final String name;
  final String subject;

  const TeacherDetailScreen({
    super.key,
    required this.email,
    required this.name,
    required this.subject,
  });

  Future<void> _send(BuildContext context) async {
    final me = FirebaseAuth.instance.currentUser?.email?.toLowerCase();
    final messenger = ScaffoldMessenger.of(context);
    if (me == null) return;
    try {
      final db = FirebaseFirestore.instance;
      final ref = db.collection("requests").doc("${me}__$email");

      await db.runTransaction((transaction) async {
        final existing = await transaction.get(ref);

        if (!existing.exists) {
          transaction.set(ref, {
            "studentEmail": me,
            "teacherEmail": email,
            "teacherName": name,
            "subject": subject,
            "status": "pending",
            "createdAt": FieldValue.serverTimestamp(),
          });
          return;
        }

        final status = existing.data()?["status"];

        if (status != "removed" && status != "rejected") {
          throw StateError("Request already exists.");
        }

        transaction.update(ref, {
          "status": "pending",
          "createdAt": FieldValue.serverTimestamp(),
        });
      });
      messenger.showSnackBar(
        const SnackBar(
          content: Text("Request sent. Wait for the teacher to accept."),
        ),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            "Could not send request. You may have already requested.",
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(name)),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text("Subject: $subject"),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => _send(context),
              child: const Text("Request"),
            ),
          ],
        ),
      ),
    );
  }
}
