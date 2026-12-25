import '../../domain/entities/app_user.dart';
import '../../domain/repositories/auth_repository.dart';

class WatchSession {
  const WatchSession(this._repository);

  final AuthRepository _repository;

  AppUser? get current => _repository.currentUser;

  Stream<AppUser?> call() => _repository.watchUser();
}
