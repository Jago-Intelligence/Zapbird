import 'package:shared_preferences/shared_preferences.dart';

/// What the runner remembers between launches: whether the person turned on
/// Trusted Flutter apps, and where they put the floating reload button.
///
/// Reading or writing can fail, for instance in a test with no plugin. Then the
/// settings still work for the run, they are just not kept.
class RunnerSettings {
  RunnerSettings([SharedPreferences? prefs]) : _prefs = prefs;

  static const _trusted = 'trusted_flutter_apps';
  static const _boltX = 'reload_button_x';
  static const _boltY = 'reload_button_y';

  SharedPreferences? _prefs;
  bool _trustedApps = false;
  ({double x, double y})? _bolt;
  bool _loaded = false;

  bool get trustedApps => _trustedApps;

  /// Where the reload button sits, as fractions of the screen: x from the left
  /// edge, y from the top. Null until the person moves it.
  ({double x, double y})? get bolt => _bolt;

  bool get loaded => _loaded;

  Future<void> load() async {
    try {
      final prefs = _prefs ??= await SharedPreferences.getInstance();
      _trustedApps = prefs.getBool(_trusted) ?? false;
      final x = prefs.getDouble(_boltX);
      final y = prefs.getDouble(_boltY);
      _bolt = x == null || y == null ? null : (x: x, y: y);
    } on Object {
      return;
    } finally {
      _loaded = true;
    }
  }

  Future<void> setTrustedApps(bool value) async {
    _trustedApps = value;
    try {
      final prefs = _prefs ??= await SharedPreferences.getInstance();
      await prefs.setBool(_trusted, value);
    } on Object {
      return;
    }
  }

  Future<void> setBolt(double x, double y) async {
    _bolt = (x: x.clamp(0.0, 1.0), y: y.clamp(0.0, 1.0));
    try {
      final prefs = _prefs ??= await SharedPreferences.getInstance();
      await prefs.setDouble(_boltX, _bolt!.x);
      await prefs.setDouble(_boltY, _bolt!.y);
    } on Object {
      return;
    }
  }
}
