import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseAuthSource {
  const SupabaseAuthSource(this._auth);

  final GoTrueClient _auth;

  User? get currentUser => _auth.currentUser;

  Stream<User?> get userChanges {
    return _auth.onAuthStateChange.map((state) => state.session?.user);
  }

  Future<User?> signIn(String email, String password) async {
    final response = await _auth.signInWithPassword(
      email: email,
      password: password,
    );
    return response.user;
  }

  Future<User?> signUp(String email, String password) async {
    final response = await _auth.signUp(email: email, password: password);
    return response.session?.user;
  }

  Future<void> signOut() => _auth.signOut();
}
