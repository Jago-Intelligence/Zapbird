import '../../domain/entities/appearance.dart';
import '../../domain/repositories/appearance_repository.dart';

class LoadAppearance {
  const LoadAppearance(this._repository);

  final AppearanceRepository _repository;

  Future<Appearance> call() => _repository.load();
}
