import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runner/bytecode/project_assets.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

Uint8List bytes(String text) => Uint8List.fromList(utf8.encode(text));

String digestOf(List<int> data) => (StreamingDigest()..add(data)).close();

AssetBundleManifest manifestOf(Map<String, String> files) {
  final entries = [
    for (final entry in files.entries)
      BundleFile.fromJson({
        'path': entry.key,
        'digest': digestOf(bytes(entry.value)),
        'size': bytes(entry.value).length,
      }),
  ]..sort((a, b) => a.path.compareTo(b.path));
  return AssetBundleManifest.fromJson({
    'schemaVersion': 1,
    'digest': kernelBundleDigest(entries),
    'files': [for (final file in entries) file.toJson()],
  });
}

class _Inner implements BinaryMessenger {
  final sent = <String>[];
  @override
  Future<void> handlePlatformMessage(
    String channel,
    ByteData? data,
    PlatformMessageResponseCallback? callback,
  ) async {}
  @override
  Future<ByteData?>? send(String channel, ByteData? message) {
    sent.add(channel);
    return Future.value(ByteData.sublistView(bytes('from the runner')));
  }

  @override
  void setMessageHandler(String channel, MessageHandler? handler) {}
}

ByteData key(String path) =>
    ByteData.sublistView(bytes(Uri(path: Uri.encodeFull(path)).path));

String text(ByteData? data) => utf8.decode(
  data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => ProjectAssetOverlay.replace(null));

  group('download', () {
    test('fetches every file and checks it', () async {
      final files = {'assets/a.txt': 'alpha', 'assets/b.txt': 'beta'};
      final manifest = manifestOf(files);
      final opened = <String>[];
      final progress = <int>[];
      final assets = await ProjectAssets.download(manifest, (file) {
        opened.add(file.path);
        return Stream.value(bytes(files[file.path]!));
      }, onProgress: (done, total) => progress.add(done * 100 ~/ total));
      expect(opened, ['assets/a.txt', 'assets/b.txt']);
      expect(text(ByteData.sublistView(assets['assets/a.txt']!)), 'alpha');
      expect(assets.length, 2);
      expect(progress.last, 100);
    });

    test('the same content under two names is fetched once', () async {
      final files = {'a.txt': 'same', 'b.txt': 'same'};
      var opened = 0;
      final assets = await ProjectAssets.download(manifestOf(files), (file) {
        opened++;
        return Stream.value(bytes('same'));
      });
      expect(opened, 1);
      expect(assets['a.txt'], assets['b.txt']);
    });

    test('a file with the wrong content is refused', () {
      final manifest = manifestOf({'a.txt': 'right'});
      expect(
        ProjectAssets.download(manifest, (_) => Stream.value(bytes('wrong'))),
        throwsFormatException,
      );
    });

    test('a file that is larger than announced is refused', () {
      final manifest = manifestOf({'a.txt': 'ab'});
      expect(
        ProjectAssets.download(manifest, (_) => Stream.value(bytes('abcdef'))),
        throwsFormatException,
      );
    });

    test('a manifest that does not match its digest is refused', () {
      final real = manifestOf({'a.txt': 'x'});
      final forged = AssetBundleManifest.fromJson({
        ...real.toJson(),
        'digest': 'f' * 64,
      });
      expect(
        ProjectAssets.download(forged, (_) => Stream.value(bytes('x'))),
        throwsFormatException,
      );
    });
  });

  group('fonts', () {
    ProjectAssets withFonts(Object manifest, Map<String, String> files) =>
        ProjectAssets({
          'FontManifest.json': bytes(jsonEncode(manifest)),
          for (final entry in files.entries) entry.key: bytes(entry.value),
        });

    test('the families of the project are listed with their files', () {
      final assets = withFonts(
        [
          {
            'family': 'Brand',
            'fonts': [
              {'asset': 'fonts/Brand-Regular.ttf'},
              {'asset': 'fonts/Brand-Bold.ttf', 'weight': 700},
            ],
          },
          {
            'family': 'packages/icons/Icons',
            'fonts': [
              {'asset': 'packages/icons/Icons.ttf'},
            ],
          },
        ],
        {
          'fonts/Brand-Regular.ttf': 'r',
          'fonts/Brand-Bold.ttf': 'b',
          'packages/icons/Icons.ttf': 'i',
        },
      );
      final fonts = assets.fonts();
      expect(fonts.keys, ['Brand', 'packages/icons/Icons']);
      expect(fonts['Brand'], hasLength(2));
    });

    test('fonts every runner has are not loaded again', () {
      final assets = withFonts(
        [
          {
            'family': 'MaterialIcons',
            'fonts': [
              {'asset': 'fonts/MaterialIcons-Regular.otf'},
            ],
          },
        ],
        {'fonts/MaterialIcons-Regular.otf': 'm'},
      );
      expect(assets.fonts(), isEmpty);
    });

    test('a missing file or a broken manifest is ignored', () {
      expect(
        withFonts([
          {
            'family': 'Gone',
            'fonts': [
              {'asset': 'fonts/gone.ttf'},
            ],
          },
        ], {}).fonts(),
        isEmpty,
      );
      expect(
        ProjectAssets({'FontManifest.json': bytes('not json')}).fonts(),
        isEmpty,
      );
      expect(ProjectAssets({}).fonts(), isEmpty);
    });
  });

  group('font lifecycle', () {
    ProjectAssets brand(String content) => ProjectAssets({
      'FontManifest.json': bytes(
        jsonEncode([
          {
            'family': 'Brand',
            'fonts': [
              {'asset': 'fonts/Brand.ttf'},
            ],
          },
        ]),
      ),
      'fonts/Brand.ttf': bytes(content),
    });
    setUp(ProjectAssetOverlay.forgetFonts);

    test(
      'a font is registered once however often the project is saved',
      () async {
        final registered = <String>[];
        Future<void> register(String family, List<Uint8List> files) async =>
            registered.add(family);
        expect(
          await ProjectAssetOverlay.loadFonts(brand('a'), register: register),
          1,
        );
        expect(
          await ProjectAssetOverlay.loadFonts(brand('a'), register: register),
          0,
        );
        expect(registered, ['Brand']);
      },
    );

    test('a font whose file changed is registered again', () async {
      final registered = <String>[];
      Future<void> register(String family, List<Uint8List> files) async =>
          registered.add(family);
      await ProjectAssetOverlay.loadFonts(brand('a'), register: register);
      await ProjectAssetOverlay.loadFonts(brand('b'), register: register);
      expect(registered, ['Brand', 'Brand']);
    });
  });

  group('overlay', () {
    test('serves the project first and leaves the manifests alone', () {
      ProjectAssetOverlay.replace(
        ProjectAssets({
          'assets/backend.json': bytes('{}'),
          'AssetManifest.bin': bytes('project manifest'),
          'FontManifest.json': bytes('[]'),
        }),
      );
      expect(ProjectAssetOverlay.lookup('assets/backend.json'), isNotNull);
      expect(ProjectAssetOverlay.lookup('AssetManifest.bin'), isNull);
      expect(ProjectAssetOverlay.lookup('FontManifest.json'), isNull);
      expect(ProjectAssetOverlay.lookup('assets/other.json'), isNull);
    });

    test('nothing is served once the project ends', () {
      ProjectAssetOverlay.replace(ProjectAssets({'a.txt': bytes('x')}));
      ProjectAssetOverlay.replace(null);
      expect(ProjectAssetOverlay.lookup('a.txt'), isNull);
    });

    test('rootBundle reads go to the project when it has the asset', () async {
      final messenger = AssetOverlayMessenger(_Inner());
      ProjectAssetOverlay.replace(
        ProjectAssets({'assets/my file.json': bytes('project data')}),
      );
      final found = await messenger.send(
        'flutter/assets',
        key('assets/my file.json'),
      );
      expect(text(found), 'project data');
    });

    test('anything else goes on to the runner', () async {
      final inner = _Inner();
      final messenger = AssetOverlayMessenger(inner);
      ProjectAssetOverlay.replace(ProjectAssets({'a.txt': bytes('x')}));
      expect(
        text(
          await messenger.send('flutter/assets', key('assets/brand/logo.png')),
        ),
        'from the runner',
      );
      expect(
        text(await messenger.send('flutter/assets', key('AssetManifest.bin'))),
        'from the runner',
      );
      await messenger.send('flutter/platform', null);
      expect(inner.sent, [
        'flutter/assets',
        'flutter/assets',
        'flutter/platform',
      ]);
    });
  });

  group('bundle', () {
    test('serves the project assets and falls back for the rest', () async {
      final fallback = _FallbackBundle();
      final bundle = ProjectAssetBundle(
        ProjectAssets({'assets/a.txt': bytes('mine')}),
        fallback,
      );
      expect(await bundle.loadString('assets/a.txt'), 'mine');
      expect(await bundle.loadString('assets/other.txt'), 'runner');
      expect(fallback.loaded, ['assets/other.txt']);
    });
  });
}

class _FallbackBundle extends CachingAssetBundle {
  final loaded = <String>[];
  @override
  Future<ByteData> load(String key) async {
    loaded.add(key);
    return ByteData.sublistView(bytes('runner'));
  }
}
