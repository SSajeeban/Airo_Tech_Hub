import "dart:convert";
import "package:cloud_firestore/cloud_firestore.dart";
import "package:crypto/crypto.dart";
import "../mock_data.dart";

int memberIdFor(String email) {
  final digest = sha256.convert(utf8.encode(email.trim().toLowerCase()));
  var id = 0;
  for (final byte in digest.bytes.take(6)) {
    id = id * 256 + byte;
  }
  return id;
}

Future<Member?> loadMember(String email) async {
  final key = email.trim().toLowerCase();
  final doc = await FirebaseFirestore.instance.collection("members").doc(key).get();
  final data = doc.data();
  if (data == null) return null;
  return Member(
    id: memberIdFor(key),
    name: data["name"] as String? ?? key.split("@").first,
    phone: data["phone"] as String? ?? "",
    groupId: 0,
  );
}
