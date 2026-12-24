import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

class FirebaseIdentityService {
  static Future<String?> currentEmail() async {
    if (Firebase.apps.isEmpty) return null;

    final auth = FirebaseAuth.instance;
    final user = auth.currentUser;

    if (user == null) return null;

    final email = user.email?.trim().toLowerCase();

    if (email != null && email.isNotEmpty) {
      return email;
    }

    final phone = user.phoneNumber;

    if (phone == null || phone.isEmpty) return null;

    final doc = await FirebaseFirestore.instance
        .collection('phoneIndex')
        .doc(phone)
        .get();

    if (auth.currentUser?.uid != user.uid) return null;

    final mappedEmail = doc.data()?['email'];

    if (mappedEmail is! String) return null;

    final result = mappedEmail.trim().toLowerCase();

    return result.isEmpty ? null : result;
  }
}
