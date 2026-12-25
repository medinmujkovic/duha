import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Prijava: email i lozinka ili Google nalog (preko Firebase Auth).
class AuthService {
  AuthService([FirebaseAuth? auth]) : _override = auth;

  final FirebaseAuth? _override;
  FirebaseAuth get _auth => _override ?? FirebaseAuth.instance;

  /// Ime unijeto pri registraciji. Firebase javi novog korisnika prije nego
  /// što se ime upiše u nalog, pa ga ovdje čuvamo za prvo postavljanje profila.
  String? pendingName;

  Stream<User?> authStateChanges() => _auth.authStateChanges();
  User? get currentUser => _auth.currentUser;

  Future<void> signInWithEmail(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email.trim(), password: password);

  Future<void> register(String name, String email, String password) async {
    pendingName = name.trim();
    final cred =
        await _auth.createUserWithEmailAndPassword(email: email.trim(), password: password);
    await cred.user?.updateDisplayName(name.trim());
  }

  Future<void> sendPasswordReset(String email) =>
      _auth.sendPasswordResetEmail(email: email.trim());

  Future<void> signInWithGoogle() async {
    final provider = GoogleAuthProvider()..addScope('email');
    if (kIsWeb) {
      await _auth.signInWithPopup(provider);
    } else {
      await _auth.signInWithProvider(provider);
    }
  }

  Future<void> updateDisplayName(String name) async =>
      _auth.currentUser?.updateDisplayName(name);

  Future<void> signOut() => _auth.signOut();

  static String displayNameOf(User u) {
    final n = u.displayName?.trim();
    if (n != null && n.isNotEmpty) return n;
    final e = u.email ?? '';
    return e.contains('@') ? e.split('@').first : 'Korisnik';
  }
}
