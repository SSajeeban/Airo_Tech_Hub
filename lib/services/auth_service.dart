import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'test_secret.dart';

enum UserRole { admin, member, none }

class AuthFailure implements Exception {
  final String message;
  const AuthFailure(this.message);

  @override
  String toString() => message;
}

class GoogleSignInResult {
  final UserRole role;
  final bool needsProfile;
  final String email;
  const GoogleSignInResult(this.role, this.needsProfile, this.email);
}

class AuthService {
  AuthService._();

  static final AuthService instance = AuthService._();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  User? get currentUser => _auth.currentUser;

  String _clean(String email) => email.trim().toLowerCase();

  /// Role is decided by which collection holds a document named by the email.
  /// admins/{email} -> admin, members/{email} -> member.
  Future<UserRole> roleFor(String email) async {
    final id = _clean(email);
    if (id.isEmpty) {
      final ph = _auth.currentUser?.phoneNumber;
      if (ph != null && ph.isNotEmpty) return _roleForPhone(ph);
      return UserRole.none;
    }
    final admin = await _db.collection('admins').doc(id).get();
    if (admin.exists) return UserRole.admin;
    final member = await _db.collection('members').doc(id).get();
    if (member.exists) return UserRole.member;
    return UserRole.none;
  }

  Future<UserRole> _safeRole(String email) async {
    try {
      return await roleFor(email);
    } on FirebaseException {
      throw const AuthFailure('Could not check your access. Try again.');
    }
  }

  Future<UserRole> signIn(String email, String password) async {
    try {
      await _auth.signInWithEmailAndPassword(
        email: _clean(email),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_messageFor(e.code));
    }

    final signedInUser = _auth.currentUser;
    if (signedInUser != null && !signedInUser.emailVerified) {
      try {
        await signedInUser.sendEmailVerification();
      } catch (_) {
        // Sign out below even if the mail could not be sent.
      }
      await _auth.signOut();
      throw const AuthFailure('Verify your email first. Check your inbox or try again later.');
    }

    UserRole role;
    try {
      role = await _safeRole(email);
    } on AuthFailure {
      await _auth.signOut();
      rethrow;
    }

    if (role == UserRole.none) {
      await _auth.signOut();
      throw const AuthFailure('Access not allowed. Contact your admin.');
    }
    return role;
  }

  /// Creates the account and sends a verification mail. signIn checks access.
  /// An account alone gives no access. Role comes from Firestore.
  Future<void> createAccount(
    String email,
    String password, {
    required String name,
    required String nic,
    required String phone,
  }) async {
    UserCredential cred;
    try {
      cred = await _auth.createUserWithEmailAndPassword(
        email: _clean(email),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_messageFor(e.code));
    }

    final id = _clean(email);
    try {
      await _db.collection('members').doc(id).set({
        'name': name.trim(),
        'nic': nic.trim(),
        'phone': phone.trim(),
        'email': id,
      });
    } on FirebaseException {
      await cred.user?.delete();
      throw const AuthFailure('Could not save your details. Try again.');
    }

    try {
      await cred.user?.sendEmailVerification();
    } catch (_) {
      // signIn sends the mail again if it did not go out now.
    }
    await _auth.signOut();
  }

  /// Google sign-in through Firebase (opens the Google account chooser).
  /// Returns null if the person closed the Google window.
  /// needsProfile is true when the account has no admins/members record yet.
  Future<GoogleSignInResult?> signInWithGoogle() async {
    try {
      await _auth.signInWithProvider(GoogleAuthProvider());
    } on FirebaseAuthException catch (e) {
      if (e.code == 'canceled' ||
          e.code == 'web-context-canceled' ||
          e.code == 'popup-closed-by-user') {
        return null;
      }
      throw AuthFailure(_messageFor(e.code));
    }

    final email = _auth.currentUser?.email;
    if (email == null) {
      await _auth.signOut();
      throw const AuthFailure('Something went wrong. Try again.');
    }

    UserRole role;
    try {
      role = await _safeRole(email);
    } on AuthFailure {
      await _auth.signOut();
      rethrow;
    }
    return GoogleSignInResult(role, role == UserRole.none, _clean(email));
  }

  /// Saves name, NIC and phone for a Google account with no members record.
  Future<void> completeGoogleProfile({
    required String name,
    required String nic,
    required String phone,
  }) async {
    final email = _auth.currentUser?.email;
    if (email == null) {
      throw const AuthFailure('Something went wrong. Try again.');
    }
    final id = _clean(email);
    try {
      await _db.collection('members').doc(id).set({
        'name': name.trim(),
        'nic': nic.trim(),
        'phone': phone.trim(),
        'email': id,
      });
    } on FirebaseException {
      throw const AuthFailure('Could not save your details. Try again.');
    }
  }

  Future<void> resetPassword(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: _clean(email));
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_messageFor(e.code));
    }
  }

    String _toE164(String phone) {
    final d = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (d.startsWith('+')) return d;
    if (d.startsWith('0')) return '+94${d.substring(1)}';
    return '+94$d';
  }

  /// Sends the SMS code and returns the verificationId.
  Future<String> sendPhoneCode(String phone) async {
    final completer = Completer<String>();
    await _auth.verifyPhoneNumber(
      phoneNumber: _toE164(phone),
      timeout: const Duration(seconds: 60),
      verificationCompleted: (_) {},
      verificationFailed: (e) {
        if (!completer.isCompleted) {
          completer.completeError(AuthFailure(_messageFor(e.code)));
        }
      },
      codeSent: (id, _) {
        if (!completer.isCompleted) completer.complete(id);
      },
      codeAutoRetrievalTimeout: (_) {},
    );
    return completer.future;
  }

  String? _cachedPhoneEmail;

  /// Email of the signed-in user. For phone sign-in it comes from phoneIndex.
  /// Phone users get a value after verifyPhoneCode or memberEmailForCurrentUser.
  String? get currentEmail {
    final e = _auth.currentUser?.email;
    if (e != null && e.isNotEmpty) return _clean(e);
    return _cachedPhoneEmail;
  }

  /// Reads phoneIndex/{+94...} and caches the email and role.
  Future<UserRole> _roleForPhone(String phone) async {
    final doc = await _db.collection('phoneIndex').doc(_toE164(phone)).get();
    final data = doc.data();
    if (!doc.exists || data == null) return UserRole.none;
    final email = (data['email'] ?? '').toString().trim().toLowerCase();
    final role = (data['role'] ?? '').toString();
    if (email.isEmpty) return UserRole.none;
    _cachedPhoneEmail = email;
    if (role == 'admin') return UserRole.admin;
    if (role == 'member') return UserRole.member;
    return UserRole.none;
  }
  /// Confirms the code, signs in, then decides the role from the phone field.
  Future<UserRole> verifyPhoneCode(
    String verificationId,
    String code,
    String phone,
  ) async {
    try {
      await _auth.signInWithCredential(
        PhoneAuthProvider.credential(
          verificationId: verificationId,
          smsCode: code.trim(),
        ),
      );
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_messageFor(e.code));
    }

    UserRole role;
    try {
      role = await _roleForPhone(phone);
    } on FirebaseException {
      await _auth.signOut();
      throw const AuthFailure('Could not check your access. Try again.');
    }
    if (role == UserRole.none) {
      await _auth.signOut();
      throw const AuthFailure('Access not allowed. Contact your admin.');
    }
    return role;
  }

  /// Email id of the signed-in user. For phone sign-in it comes from phoneIndex.
  Future<String?> memberEmailForCurrentUser() async {
    final u = _auth.currentUser;
    if (u == null) return null;
    final e = u.email;
    if (e != null && e.isNotEmpty) return _clean(e);
    final ph = u.phoneNumber;
    if (ph == null || ph.isEmpty) return null;
    if (_cachedPhoneEmail == null) await _roleForPhone(ph);
    return _cachedPhoneEmail;
  }
  // TEST ONLY: remove before release. Maps test numbers to test accounts.
  static const Map<String, String> _testPhoneEmails = {
    '+94771000001': 'admin1@example.com',
    '+94771000002': 'admin2@example.com',
    '+94771000003': 'admin3@example.com',
    '+94773000001': 'member1@example.com',
    '+94773000002': 'member2@example.com',
    '+94773000003': 'member3@example.com',
  };

  bool isTestPhone(String phone) =>
      _testPhoneEmails.containsKey(_toE164(phone));

  /// Checks the test OTP, then signs in with the matching test account.
  Future<UserRole> signInWithTestPhone(String phone, String otp) async {
    final email = _testPhoneEmails[_toE164(phone)];
    if (email == null) throw const AuthFailure('Enter a valid mobile number');
    if (otp.trim() != '123456') throw const AuthFailure('Incorrect code');
    return signIn(email, kTestPw);
  }

  Future<void> signOut() => _auth.signOut();

  String _messageFor(String code) {
    switch (code) {
      case 'invalid-email':
        return 'Enter a valid email';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Incorrect email or password';
      case 'email-already-in-use':
        return 'This email already has an account. Sign in instead.';
      case 'weak-password':
        return 'Password must be at least 6 characters';
      case 'network-request-failed':
        return 'No internet connection';
      case 'invalid-phone-number':
        return 'Enter a valid mobile number';
      case 'invalid-verification-code':
        return 'Incorrect code';
      case 'session-expired':
        return 'Code expired. Request a new one.';
      case 'too-many-requests':
        return 'Too many attempts. Try again later.';
      default:
        return 'Something went wrong ($code)';
    }
  }
}
