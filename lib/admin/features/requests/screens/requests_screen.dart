import 'manage_reminders_dialog.dart';

import "package:cloud_firestore/cloud_firestore.dart";
import "package:firebase_auth/firebase_auth.dart";
import "package:material_ui/material_ui.dart";
import "package:go_router/go_router.dart";

class RequestsScreen extends StatefulWidget {
  const RequestsScreen({super.key});

  @override
  State<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends State<RequestsScreen> {
  final Set<String> _busy = {};

  Future<void> _accept(DocumentSnapshot<Map<String, dynamic>> d) async {
    final data = d.data()!;
    final batch = FirebaseFirestore.instance.batch();

    batch.update(d.reference, {"status": "accepted"});

    batch.set(
      FirebaseFirestore.instance
          .collection("members")
          .doc(data["studentEmail"] as String),
      {
        "teacherIds": FieldValue.arrayUnion([data["teacherEmail"]]),
      },
      SetOptions(merge: true),
    );

    await batch.commit();
  }

  Future<void> _reject(DocumentSnapshot<Map<String, dynamic>> d) =>
      d.reference.update({"status": "rejected"});

  Future<void> _removeMember(DocumentSnapshot<Map<String, dynamic>> d) async {
    if (_busy.contains(d.id)) return;

    setState(() => _busy.add(d.id));

    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text("Remove member?"),
          content: const Text(
            "This member will need to send a new request to join again.",
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text("Cancel"),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(
                "Remove",
                style: TextStyle(
                  color: Theme.of(dialogContext).colorScheme.error,
                ),
              ),
            ),
          ],
        ),
      );

      if (confirmed != true || !mounted) return;

      final data = d.data()!;
      final db = FirebaseFirestore.instance;
      final batch = db.batch();

      batch.update(d.reference, {"status": "removed"});

      batch.update(
        db.collection("members").doc(data["studentEmail"] as String),
        {
          "teacherIds": FieldValue.arrayRemove([data["teacherEmail"]]),
        },
      );

      await batch.commit();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Member removed successfully.")),
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Could not remove member. Try again.")),
      );
    } finally {
      if (mounted) {
        setState(() => _busy.remove(d.id));
      }
    }
  }

  Future<void> _showReminder(Map<String, dynamic> data) async {
    await showDialog<void>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: false,
      builder: (_) => ManageRemindersDialog(
        studentEmail: data["studentEmail"]?.toString() ?? "",
        teacherName: data["teacherName"]?.toString() ?? "",
        teacherEmail: data["teacherEmail"]?.toString() ?? "",
      ),
    );
  }

  String _value(dynamic value) {
    final text = value?.toString().trim() ?? "";
    return text.isEmpty ? "Not available" : text;
  }

  Widget _detail(String label, dynamic value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 60,
            child: Text(label, style: const TextStyle(fontSize: 12)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _value(value),
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showDetails(Map<String, dynamic> data) async {
    final email = data["studentEmail"]?.toString() ?? "";

    final future = email.isEmpty
        ? Future<DocumentSnapshot<Map<String, dynamic>>?>.value(null)
        : FirebaseFirestore.instance.collection("members").doc(email).get();

    await showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (dialogContext) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        titlePadding: const EdgeInsets.fromLTRB(16, 14, 8, 0),
        contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        title: Row(
          children: [
            const Expanded(
              child: Text("Member Details", style: TextStyle(fontSize: 16)),
            ),
            IconButton(
              icon: const Icon(Icons.close, size: 18),
              onPressed: () => Navigator.pop(dialogContext),
            ),
          ],
        ),
        content: SizedBox(
          width: 270,
          child: FutureBuilder<DocumentSnapshot<Map<String, dynamic>>?>(
            future: future,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const SizedBox(
                  height: 70,
                  child: Center(child: CircularProgressIndicator()),
                );
              }

              final member = snapshot.data?.data() ?? {};

              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Divider(),
                    _detail("Name", member["name"] ?? data["studentName"]),
                    _detail("Email", email),
                    _detail("Phone", member["phone"]),
                    _detail("Subject", data["subject"]),
                    _detail("Status", data["status"]),
                    if (snapshot.hasError)
                      const Text(
                        "Could not load additional member details.",
                        style: TextStyle(fontSize: 12),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text("Close"),
          ),
        ],
      ),
    );
  }

  Future<void> _updateRequest(
    DocumentSnapshot<Map<String, dynamic>> d,
    bool accept,
  ) async {
    if (_busy.contains(d.id)) return;

    setState(() => _busy.add(d.id));

    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(accept ? "Accept request?" : "Reject request?"),
          content: Text(
            accept
                ? "Do you want to accept this member?"
                : "Do you want to reject this request?",
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text("Cancel"),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(accept ? "Accept" : "Reject"),
            ),
          ],
        ),
      );

      if (confirmed != true || !mounted) return;

      if (accept) {
        await _accept(d);
      } else {
        await _reject(d);
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(accept ? "Request accepted." : "Request rejected."),
        ),
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Could not update request. Try again.")),
      );
    } finally {
      if (mounted) {
        setState(() => _busy.remove(d.id));
      }
    }
  }

  Widget _requestItem(QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final data = d.data();
    final email = data["studentEmail"]?.toString() ?? "";
    final name = data["studentName"]?.toString().trim() ?? "";
    final status = data["status"]?.toString() ?? "";
    final pending = status == "pending";
    final busy = _busy.contains(d.id);
    final colors = Theme.of(context).colorScheme;

    const green = Color(0xFF198F79);
    final red = colors.error;

    final buttonStyle = OutlinedButton.styleFrom(
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      textStyle: const TextStyle(fontSize: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: green.withValues(alpha: 0.12),
                child: const Icon(Icons.person_outline, size: 20, color: green),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? email : name,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface,
                      ),
                    ),
                    if (name.isNotEmpty)
                      Text(
                        email,
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    Text(
                      "${data["subject"] ?? ""} - $status",
                      style: TextStyle(
                        fontSize: 12,
                        color: status == "accepted"
                            ? green
                            : status == "rejected"
                            ? red
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: buttonStyle,
                  onPressed: busy ? null : () => _showDetails(data),
                  child: const Text("Details"),
                ),
              ),
              if (pending) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: green,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      textStyle: const TextStyle(fontSize: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: busy ? null : () => _updateRequest(d, true),
                    child: const Text("Accept"),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    style: buttonStyle.copyWith(
                      foregroundColor: WidgetStatePropertyAll(red),
                      side: WidgetStatePropertyAll(BorderSide(color: red)),
                    ),
                    onPressed: busy ? null : () => _updateRequest(d, false),
                    child: const Text("Reject"),
                  ),
                ),
              ] else if (status == "accepted") ...[
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    style: buttonStyle.copyWith(
                      foregroundColor: WidgetStatePropertyAll(red),
                      side: WidgetStatePropertyAll(BorderSide(color: red)),
                    ),
                    onPressed: busy ? null : () => _removeMember(d),
                    child: const Text("Remove"),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    style: buttonStyle.copyWith(
                      foregroundColor: const WidgetStatePropertyAll(green),
                      side: const WidgetStatePropertyAll(
                        BorderSide(color: green),
                      ),
                    ),
                    onPressed: busy ? null : () => _showReminder(data),
                    child: const Text("Reminder"),
                  ),
                ),
              ] else ...[
                const Spacer(flex: 2),
              ],
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = FirebaseAuth.instance.currentUser?.email?.toLowerCase() ?? "";

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: "Back",
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go("/app");
            }
          },
        ),
        title: const Text("Requests"),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection("requests")
            .where("teacherEmail", isEqualTo: me)
            .snapshots(),
        builder: (context, snap) {
          if (snap.hasError) {
            return const Center(child: Text("Could not load requests."));
          }

          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snap.data!.docs.toList();

          docs.sort(
            (a, b) => (a.data()["status"] == "pending" ? 0 : 1).compareTo(
              b.data()["status"] == "pending" ? 0 : 1,
            ),
          );

          if (docs.isEmpty) {
            return const Center(child: Text("No requests yet."));
          }

          return ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: docs.length,
            itemBuilder: (context, index) => _requestItem(docs[index]),
            separatorBuilder: (_, _) => const Divider(height: 1),
          );
        },
      ),
    );
  }
}

