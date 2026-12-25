import '../entities/app_user.dart';

abstract interface class AuthRepository {
  AppUser? get currentUser;

  Stream<AppUser?> watchUser();

  Future<AppUser?> signIn(String email, String password);

  Future<AppUser?> signUp(String email, String password);

  Future<void> signOut();
}
