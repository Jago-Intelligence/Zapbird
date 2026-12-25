import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LessonProgress extends ChangeNotifier {
  LessonProgress([SharedPreferences? prefs]) : _prefs = prefs;

  static const _key = 'learn_done';

  SharedPreferences? _prefs;
  final _done = <String>{};

  bool isDone(String id) => _done.contains(id);

  int count(Iterable<String> ids) => ids.where(_done.contains).length;

  Future<void> load() async {
    try {
      final prefs = _prefs ??= await SharedPreferences.getInstance();
      _done.addAll(prefs.getStringList(_key) ?? const []);
      notifyListeners();
    } on Object {
      return;
    }
  }

  Future<void> set(String id, {required bool done}) async {
    if (done ? !_done.add(id) : !_done.remove(id)) return;
    notifyListeners();
    await _save();
  }

  Future<void> clear(Iterable<String> ids) async {
    _done.removeAll(ids);
    notifyListeners();
    await _save();
  }

  Future<void> _save() async {
    try {
      final prefs = _prefs ??= await SharedPreferences.getInstance();
      await prefs.setStringList(_key, _done.toList());
    } on Object {
      return;
    }
  }
}
