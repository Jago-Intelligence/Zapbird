import '../entities/appearance.dart';

abstract interface class AppearanceRepository {
  Future<Appearance> load();

  Future<void> save(Appearance appearance);
}
