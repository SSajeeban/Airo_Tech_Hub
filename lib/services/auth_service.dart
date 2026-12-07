import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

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
      case 'too-many-requests':
        return 'Too many attempts. Try again later.';
      default:
        return 'Something went wrong ($code)';
    }
  }
}
