import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:test/test.dart';
import 'package:zapbird_server/zapbird_server.dart';

void main() {
  test('a size is read from every way tar lists a file', () {
    const lines = {
      // GNU tar.
      '-rw-r--r-- 0/0 6228992 1970-01-01 00:00 sdk/a': 6228992,
      // BSD tar, month first and day first.
      '-rw-r--r--  0 0      0     6228992 Jan  1  1970 sdk/a': 6228992,
      '-rw-r--r--  0 0      0     6228992  1 Jan  1970 sdk/a': 6228992,
      '-rw-r--r--  0 501    20          12 26 Nov 13:08 sdk/a': 12,
      '-rw-r--r--  0 501    20          12 Nov 26 13:08 sdk/a': 12,
    };
    for (final MapEntry(key: line, value: size) in lines.entries) {
      expect(SdkStore.listedSize(line), size, reason: line);
    }
    expect(SdkStore.listedSize('-rw-r--r-- sdk/a'), isNull);
  });

  late Directory work;
  late SdkStore store;
  setUp(() async {
    work = await Directory.systemTemp.createTemp('zapbird-sdk-');
    store = SdkStore(Directory('${work.path}/home/sdk'));
  });
  tearDown(() => work.delete(recursive: true));

  /// Writes an SDK folder and packs it, as the packaging script does.
  Future<File> pack({
    String name = 'sdk-1.0.0-aaaaaaaaaaaa',
    String version = '1.0.0',
    Map<String, String> extra = const {},
    Map<String, String> tamper = const {},
    bool unlisted = false,
    bool link = false,
  }) async {
    final folder = Directory('${work.path}/build/$name');
    await Directory('${folder.path}/dart').create(recursive: true);
    final files = {'dart/tool': 'compiler', 'packages.json': '{}', ...extra};
    final hashes = <String, String>{};
    for (final entry in files.entries) {
      final file = File('${folder.path}/${entry.key}');
      await file.parent.create(recursive: true);
      await file.writeAsString(entry.value);
      hashes[entry.key] = sha256.convert(utf8.encode(entry.value)).toString();
    }
    await File('${folder.path}/sdk.json').writeAsString(
      jsonEncode({
        'schemaVersion': 1,
        'name': name,
        'version': version,
        'host': 'a' * 64,
        'files': hashes,
      }),
    );
    for (final entry in tamper.entries) {
      await File('${folder.path}/${entry.key}').writeAsString(entry.value);
    }
    if (unlisted) await File('${folder.path}/extra.txt').writeAsString('x');
    if (link) await Link('${folder.path}/shortcut').create('/etc/passwd');
    final archive = File('${work.path}/$name.tar.gz');
    final result = await Process.run('tar', [
      '-czf',
      archive.path,
      '-C',
      '${work.path}/build',
      name,
    ]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    return archive;
  }

  test('an archive is unpacked, checked and listed', () async {
    final sdk = await store.install(await pack());
    expect(sdk.version, '1.0.0');
    expect(File('${sdk.directory.path}/dart/tool').existsSync(), isTrue);
    expect((await store.list()).single.name, sdk.name);
    expect((await store.resolve()).name, sdk.name);
    expect((await store.resolve('aaaa')).name, sdk.name);
  });

  test('installing again replaces the folder', () async {
    await store.install(await pack());
    await store.install(await pack(extra: {'more.txt': 'm'}));
    expect((await store.list()), hasLength(1));
    expect(
      File('${store.root.path}/sdk-1.0.0-aaaaaaaaaaaa/more.txt').existsSync(),
      isTrue,
    );
  });

  test(
    'a file that does not match its hash is refused and nothing stays',
    () async {
      final archive = await pack(tamper: {'dart/tool': 'swapped'});
      await expectLater(
        store.install(archive),
        throwsA(
          isA<SdkException>().having(
            (e) => e.message,
            'message',
            contains('hash'),
          ),
        ),
      );
      expect(await store.list(), isEmpty);
      expect(
        store.root.listSync().where((e) => !e.path.contains('.unpack-')),
        isEmpty,
      );
    },
  );

  test('a file the manifest does not list is refused', () async {
    await expectLater(
      store.install(await pack(unlisted: true)),
      throwsA(isA<SdkException>()),
    );
    expect(await store.list(), isEmpty);
  });

  test('links in an archive are refused', () async {
    await expectLater(
      store.install(await pack(link: true)),
      throwsA(
        isA<SdkException>().having(
          (e) => e.message,
          'message',
          contains('links'),
        ),
      ),
    );
  });

  test('an archive that unpacks to far more than it is is refused', () async {
    final archive = await pack(extra: {'big.bin': 'x' * 5000});
    final small = SdkStore(
      Directory('${work.path}/small/sdk'),
      maxUnpackedBytes: 1000,
    );
    await expectLater(
      small.install(archive),
      throwsA(
        isA<SdkException>().having(
          (e) => e.message,
          'message',
          contains('more than any SDK needs'),
        ),
      ),
    );
    expect(await small.list(), isEmpty);
    // Nothing was unpacked to find out.
    expect(
      Directory('${work.path}/small/sdk').existsSync()
          ? Directory('${work.path}/small/sdk').listSync()
          : <FileSystemEntity>[],
      isEmpty,
    );
  });

  test('an archive with too many files is refused', () async {
    final archive = await pack(extra: {'a.txt': '1', 'b.txt': '2'});
    final few = SdkStore(Directory('${work.path}/few/sdk'), maxEntries: 3);
    await expectLater(few.install(archive), throwsA(isA<SdkException>()));
  });

  test('something that is not an archive is refused', () async {
    final junk = File('${work.path}/junk.tar.gz')..writeAsStringSync('nope');
    await expectLater(store.install(junk), throwsA(isA<SdkException>()));
    await expectLater(
      store.install(File('${work.path}/missing.tar.gz')),
      throwsA(isA<SdkException>()),
    );
  });

  test('with nothing installed, the way to install one is shown', () async {
    await expectLater(
      store.resolve(),
      throwsA(
        isA<SdkException>().having(
          (e) => e.message,
          'message',
          contains('zapbird sdk install'),
        ),
      ),
    );
  });

  test('several SDKs need a choice', () async {
    await store.install(await pack());
    await store.install(await pack(name: 'sdk-2.0.0-bbbbbbbbbbbb'));
    await expectLater(store.resolve(), throwsA(isA<SdkException>()));
    expect((await store.resolve('sdk-2.0.0-bbbbbbbbbbbb')).version, '1.0.0');
    await store.remove('sdk-2.0.0-bbbbbbbbbbbb');
    expect((await store.resolve()).name, 'sdk-1.0.0-aaaaaaaaaaaa');
  });

  test('a newer version of the same runner build is the one used', () async {
    await store.install(await pack());
    await store.install(
      await pack(name: 'sdk-1.0.1-aaaaaaaaaaaa', version: '1.0.1'),
    );
    expect((await store.resolve()).version, '1.0.1');
    expect((await store.resolve('aaaaaaaaaaaa')).version, '1.0.1');
    // The older one can still be named exactly.
    expect((await store.resolve('sdk-1.0.0-aaaaaaaaaaaa')).version, '1.0.0');
  });

  test('the standard folder follows ZAPBIRD_HOME, then HOME', () {
    expect(
      SdkStore.standard({'ZAPBIRD_HOME': '/f', 'HOME': '/h'}).root.path,
      '/f/sdk',
    );
    expect(SdkStore.standard({'HOME': '/h'}).root.path, '/h/.zapbird/sdk');
    expect(() => SdkStore.standard({}), throwsA(isA<SdkException>()));
  });
}
