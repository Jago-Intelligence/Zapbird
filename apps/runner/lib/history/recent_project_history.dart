import 'package:flutter/foundation.dart';
import 'recent_project_store.dart';

class RecentProjectHistory extends ChangeNotifier {
  RecentProjectHistory(this.store);
  final RecentProjectStore store;
  final _projects = <String>[];
  List<String> get projects => List.unmodifiable(_projects);
  String? error;
  Future<void>? _loading;
  Future<void> _writes = Future.value();
  bool _disposed = false;
  Future<void> load() => _loading ??= _load();
  Future<void> _load() async {
    final saved = await store.load();
    if (_disposed) return;
    _projects.addAll(saved);
    notifyListeners();
  }

  Future<void> remember(String project) async {
    await load();
    if (_disposed || !RecentProjectStore.validName(project)) return;
    _projects.remove(project);
    _projects.insert(0, project);
    if (_projects.length > RecentProjectStore.limit) _projects.removeLast();
    await _save();
  }

  Future<void> clear() async {
    await load();
    if (_disposed) return;
    _projects.clear();
    await _save();
  }

  Future<void> _save() {
    final snapshot = List<String>.of(_projects);
    notifyListeners();
    return _writes = _writes.then((_) async {
      final saved = await store.save(snapshot);
      if (_disposed) return;
      error = saved
          ? null
          : 'Recent projects could not be saved on this device.';
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
