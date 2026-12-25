import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/connection/preview_controller.dart';
import 'package:zapbird_runner/history/recent_project_history.dart';
import 'package:zapbird_runner/history/recent_project_store.dart';

void main() {
  late Directory directory;
  late RecentProjectStore store;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('zapbird-history-');
    store = RecentProjectStore(directory: () async => directory);
  });
  tearDown(() async {
    await directory.delete(recursive: true);
  });
  test(
    'recent names survive disconnect and a new controller, clear survives restart',
    () async {
      await store.save(['counter_preview', 'firebase_preview']);
      final first = PreviewController(recentStore: store);
      await first.loadRecentProjects();
      await first.disconnect();
      expect(first.recentProjects, ['counter_preview', 'firebase_preview']);
      expect(first.connected, isFalse);
      first.dispose();
      final restored = PreviewController(recentStore: store);
      await restored.loadRecentProjects();
      expect(restored.recentProjects, ['counter_preview', 'firebase_preview']);
      expect(() => restored.recentProjects.add('bad'), throwsUnsupportedError);
      await restored.clearRecentProjects();
      restored.dispose();
      expect(await store.load(), isEmpty);
      final contents = await File(
        '${directory.path}/recent_projects.json',
      ).readAsString();
      expect(jsonDecode(contents), {'version': 1, 'projects': <String>[]});
    },
  );
  test(
    'history is bounded, ordered, deduplicated and contains only names',
    () async {
      final history = RecentProjectHistory(store);
      addTearDown(history.dispose);
      for (var i = 0; i < 14; i++) {
        await history.remember('project_$i');
      }
      await history.remember('project_9');
      expect(history.projects, hasLength(10));
      expect(history.projects.first, 'project_9');
      expect(history.projects.toSet(), hasLength(10));
      expect(await store.load(), history.projects);
      final data =
          jsonDecode(
                await File(
                  '${directory.path}/recent_projects.json',
                ).readAsString(),
              )
              as Map;
      expect(data.keys, unorderedEquals(['version', 'projects']));
    },
  );
  test(
    'a delayed load cannot resurrect history after a queued clear',
    () async {
      final delayed = _DelayedStore();
      final history = RecentProjectHistory(delayed);
      addTearDown(history.dispose);
      final load = history.load();
      final remember = history.remember('new');
      final clear = history.clear();
      delayed.loaded.complete(['old']);
      await Future.wait([load, remember, clear]);
      expect(history.projects, isEmpty);
      expect(delayed.saved, isEmpty);
    },
  );
  test(
    'corrupt and oversized files are ignored and malformed names are filtered',
    () async {
      final file = File('${directory.path}/recent_projects.json');
      await file.writeAsString('{broken');
      expect(await store.load(), isEmpty);
      await file.writeAsString('x' * (33 * 1024));
      expect(await store.load(), isEmpty);
      await file.writeAsString(
        jsonEncode({
          'version': 1,
          'projects': ['valid', '', 2, 'line\nbreak', 'valid'],
        }),
      );
      expect(await store.load(), ['valid']);
    },
  );
  test(
    'storage failure preserves in-memory history and reports the problem',
    () async {
      final blocker = File('${directory.path}/blocked');
      await blocker.writeAsString('file');
      final history = RecentProjectHistory(
        RecentProjectStore(directory: () async => Directory(blocker.path)),
      );
      addTearDown(history.dispose);
      await history.remember('counter_preview');
      expect(history.projects, ['counter_preview']);
      expect(history.error, contains('could not be saved'));
    },
  );
  test(
    'a disposed controller does not notify when its history finishes loading',
    () async {
      final delayed = _DelayedStore();
      final controller = PreviewController(recentStore: delayed);
      var notices = 0;
      controller.addListener(() => notices++);
      final load = controller.loadRecentProjects();
      controller.dispose();
      delayed.loaded.complete(['old']);
      await load;
      expect(notices, 0);
    },
  );
}

class _DelayedStore extends RecentProjectStore {
  final loaded = Completer<List<String>>();
  List<String> saved = [];
  @override
  Future<List<String>> load() => loaded.future;
  @override
  Future<bool> save(List<String> projects) async {
    saved = List.of(projects);
    return true;
  }
}
