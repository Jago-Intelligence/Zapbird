import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/appearance.dart';
import '../../domain/repositories/appearance_repository.dart';

class PreferencesAppearanceRepository implements AppearanceRepository {
  const PreferencesAppearanceRepository(this._prefs);

  static const _key = 'appearance';

  final SharedPreferences _prefs;

  @override
  Future<Appearance> load() async {
    final name = _prefs.getString(_key);
    return Appearance.values.asNameMap()[name] ?? Appearance.light;
  }

  @override
  Future<void> save(Appearance appearance) async {
    await _prefs.setString(_key, appearance.name);
  }
}
