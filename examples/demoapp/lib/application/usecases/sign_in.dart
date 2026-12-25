import '../../domain/entities/app_user.dart';
import '../../domain/repositories/auth_repository.dart';
import '../validators.dart';

class SignIn {
  const SignIn(this._repository);

  final AuthRepository _repository;

  Future<AppUser?> call(String email, String password) {
    Validators.email(email);
    Validators.password(password);
    return _repository.signIn(email.trim(), password);
  }
}
