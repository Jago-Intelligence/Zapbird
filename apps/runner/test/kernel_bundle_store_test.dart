import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runner/kernel/kernel_bundle_store.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

String hash(String text) => (StreamingDigest()..add(utf8.encode(text))).close();

KernelBundleManifest bundle(Map<String, String> files) {
  final entries = [
    for (final e in files.entries)
      {
        'path': e.key,
        'digest': hash(e.value),
        'size': utf8.encode(e.value).length,
      },
  ];
  return KernelBundleManifest.fromJson({
    'schemaVersion': 1,
    'digest': kernelBundleDigest([
      for (final e in entries) BundleFile.fromJson(e),
    ]),
    'runtime': kernelProfile.toJson(),
    'flutter': {'version': '3.41.7', 'engine': 'd' * 40, 'dart': '3.11.5'},
    'files': entries,
  });
}

void main() {
  late Directory root;
  final requested = <String>[];
  setUp(() async {
    root = await Directory.systemTemp.createTemp('zapbird_store_');
    requested.clear();
  });
  tearDown(() => root.delete(recursive: true));

  BundleFileOpener serving(
    Map<String, String> files, {
    Map<String, String>? corrupt,
  }) => (file) {
    requested.add(file.path);
    final text = corrupt?[file.path] ?? files[file.path]!;
    return Stream.fromIterable([utf8.encode(text)]);
  };

  test(
    'files are downloaded, verified and laid out as flutter_assets',
    () async {
      final files = {
        'kernel_blob.bin': 'program',
        'fonts/a.ttf': 'font',
        'assets/b.png': 'png',
      };
      final store = KernelBundleStore(root);
      final progress = <int>[];
      final directory = await store.prepare(
        bundle(files),
        serving(files),
        onProgress: (done, total) => progress.add(done * 100 ~/ total),
      );
      for (final e in files.entries) {
        expect(
          File('${directory.path}/flutter_assets/${e.key}').readAsStringSync(),
          e.value,
        );
      }
      expect(
        File('${directory.path}/Info.plist').readAsStringSync(),
        contains('FLTAssetsPath'),
      );
      expect(progress.last, 100);
    },
  );

  test('only files that changed are downloaded again', () async {
    final store = KernelBundleStore(root);
    final first = {'kernel_blob.bin': 'v1', 'assets/big.bin': 'unchanged'};
    await store.prepare(bundle(first), serving(first));
    requested.clear();
    final second = {'kernel_blob.bin': 'v2', 'assets/big.bin': 'unchanged'};
    final directory = await store.prepare(bundle(second), serving(second));
    expect(requested, ['kernel_blob.bin']);
    expect(
      File(
        '${directory.path}/flutter_assets/kernel_blob.bin',
      ).readAsStringSync(),
      'v2',
    );
  });

  test('identical files are fetched once', () async {
    final files = {'kernel_blob.bin': 'p', 'a.txt': 'same', 'b.txt': 'same'};
    await KernelBundleStore(root).prepare(bundle(files), serving(files));
    expect(requested.where((p) => p.endsWith('.txt')), hasLength(1));
  });

  test('a corrupted download is refused and leaves nothing behind', () async {
    final files = {'kernel_blob.bin': 'program', 'a.txt': 'text'};
    final store = KernelBundleStore(root);
    await expectLater(
      store.prepare(bundle(files), serving(files, corrupt: {'a.txt': 'TEXT'})),
      throwsStateError,
    );
    final objects = Directory('${root.path}/objects');
    expect(
      objects.listSync().map((e) => e.uri.pathSegments.last),
      isNot(contains(hash('TEXT'))),
    );
    expect(Directory('${root.path}/partial').listSync(), isEmpty);
    // A good retry works.
    await store.prepare(bundle(files), serving(files));
  });

  test('a short or long file is refused', () async {
    final files = {'kernel_blob.bin': 'program'};
    for (final text in ['prog', 'program and more']) {
      await expectLater(
        KernelBundleStore(root).prepare(
          bundle(files),
          serving(files, corrupt: {'kernel_blob.bin': text}),
        ),
        throwsStateError,
        reason: text,
      );
    }
  });

  test('a manifest whose digest does not match its files is refused', () async {
    final manifest = bundle({'kernel_blob.bin': 'p'});
    final forged = KernelBundleManifest.fromJson({
      ...manifest.toJson(),
      'digest': 'f' * 64,
    });
    await expectLater(
      KernelBundleStore(root).prepare(forged, (_) => const Stream.empty()),
      throwsStateError,
    );
  });

  test('old bundles and unused files are removed', () async {
    final store = KernelBundleStore(root);
    final first = {'kernel_blob.bin': 'v1', 'old.txt': 'old'};
    final old = await store.prepare(bundle(first), serving(first));
    await store.activate(bundle(first), old, launch: () async {});
    final second = {'kernel_blob.bin': 'v2'};
    final next = await store.prepare(bundle(second), serving(second));
    expect(await old.exists(), isTrue);
    await store.activate(bundle(second), next, launch: () async {});
    expect(Directory('${root.path}/bundles').listSync(), hasLength(1));
    expect(Directory('${root.path}/objects').listSync(), hasLength(1));
  });

  test(
    'a bundle that is already laid out is reused, not copied again',
    () async {
      final store = KernelBundleStore(root);
      final files = {'kernel_blob.bin': 'program', 'a.txt': 'text'};
      final first = await store.prepare(bundle(files), serving(files));
      final asset = File('${first.path}/flutter_assets/a.txt');
      final before = asset.statSync().changed;
      requested.clear();
      final again = await store.prepare(bundle(files), serving(files));
      expect(again.path, first.path);
      expect(requested, isEmpty);
      expect(asset.statSync().changed, before);
    },
  );

  test('a half-written bundle is rebuilt', () async {
    final store = KernelBundleStore(root);
    final files = {'kernel_blob.bin': 'program'};
    final directory = await store.prepare(bundle(files), serving(files));
    File('${directory.path}/.complete').deleteSync();
    File('${directory.path}/flutter_assets/kernel_blob.bin').deleteSync();
    final repaired = await store.prepare(bundle(files), serving(files));
    expect(repaired.path, isNot(directory.path));
    expect(
      File(
        '${repaired.path}/flutter_assets/kernel_blob.bin',
      ).readAsStringSync(),
      'program',
    );
  });
  test('a failed preparation leaves the active bundle readable', () async {
    final store = KernelBundleStore(root);
    final first = {'kernel_blob.bin': 'v1', 'late.txt': 'still used'};
    final active = await store.prepare(bundle(first), serving(first));
    await store.activate(bundle(first), active, launch: () async {});
    final next = {'kernel_blob.bin': 'v2'};
    await expectLater(
      store.prepare(
        bundle(next),
        serving(next, corrupt: {'kernel_blob.bin': 'xx'}),
      ),
      throwsStateError,
    );
    expect(
      await File('${active.path}/flutter_assets/late.txt').readAsString(),
      'still used',
    );
  });

  test('a launch failure does not collect the previous bundle', () async {
    final store = KernelBundleStore(root);
    final first = {'kernel_blob.bin': 'v1', 'late.txt': 'still used'};
    final active = await store.prepare(bundle(first), serving(first));
    await store.activate(bundle(first), active, launch: () async {});
    final next = {'kernel_blob.bin': 'v2'};
    final replacement = await store.prepare(bundle(next), serving(next));
    Future<void> launch() async => throw StateError('engine failed');
    await expectLater(
      store.activate(bundle(next), replacement, launch: launch),
      throwsStateError,
    );
    expect(
      await File('${active.path}/flutter_assets/late.txt').readAsString(),
      'still used',
    );
  });

  test('same-size corrupted cache objects are downloaded again', () async {
    final store = KernelBundleStore(root);
    final files = {'kernel_blob.bin': 'good'};
    final old = await store.prepare(bundle(files), serving(files));
    await File('${root.path}/objects/${hash('good')}').writeAsString('evil');
    await File('${old.path}/.complete').delete();
    requested.clear();
    final repaired = await store.prepare(bundle(files), serving(files));
    expect(requested, ['kernel_blob.bin']);
    expect(
      await File(
        '${repaired.path}/flutter_assets/kernel_blob.bin',
      ).readAsString(),
      'good',
    );
  });

  test(
    'completed layouts are checked and repaired without mutating old files',
    () async {
      final store = KernelBundleStore(root);
      final files = {'kernel_blob.bin': 'good'};
      final old = await store.prepare(bundle(files), serving(files));
      final asset = File('${old.path}/flutter_assets/kernel_blob.bin');
      await asset.writeAsString('evil');
      requested.clear();
      final repaired = await store.prepare(bundle(files), serving(files));
      expect(repaired.path, isNot(old.path));
      expect(requested, isEmpty);
      expect(await asset.readAsString(), 'evil');
      expect(
        await File(
          '${repaired.path}/flutter_assets/kernel_blob.bin',
        ).readAsString(),
        'good',
      );
    },
  );
}
