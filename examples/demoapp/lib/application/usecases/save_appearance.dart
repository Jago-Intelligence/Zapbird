import '../../domain/entities/appearance.dart';
import '../../domain/repositories/appearance_repository.dart';

class SaveAppearance {
  const SaveAppearance(this._repository);

  final AppearanceRepository _repository;

  Future<void> call(Appearance appearance) => _repository.save(appearance);
}
