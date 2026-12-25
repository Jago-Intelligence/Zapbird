import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_server/zapbird_server.dart';

import 'support/bytecode_fixture.dart';

void main() {
  late Directory directory;
  tearDown(() => directory.delete(recursive: true));
  late Directory cache;
  setUpAll(() async {
    cache = await Directory.systemTemp.createTemp('fgo_verified_');
    // The list keeps only files under its own folder, as the SDKs are.
    VerifiedFiles.storage = () =>
        File('${cache.path}/cache/verified-files.json');
  });
  tearDownAll(() => cache.delete(recursive: true));

  Matcher rejects(String text) => throwsA(
    isA<BytecodeHostException>().having(
      (e) => e.message,
      'message',
      contains(text),
    ),
  );

  test('a prepared host opens and names its build', () async {
    directory = await hostFixture();
    final host = await BytecodeHost.open(directory);
    expect(host.digest, matches(RegExp(r'^[a-f0-9]{64}$')));
    expect(host.bundled, {'get': '4.7.3', 'provider': '6.1.5+1'});
    expect(host.isShared('get'), isTrue);
    expect(host.isShared('nested'), isTrue);
    expect(host.isShared('flutter'), isTrue);
    expect(host.isShared('flutter_localizations'), isTrue);
    expect(host.isShared('http'), isFalse);
  });

  test('the same host always has the same digest', () async {
    directory = await hostFixture();
    final first = await BytecodeHost.open(directory);
    final second = await BytecodeHost.open(directory);
    expect(second.digest, first.digest);
  });

  test('a file changed after a good check is still refused', () async {
    directory = await hostFixture();
    // Checked once, so it is remembered.
    await BytecodeHost.open(directory);
    final file = File('${directory.path}/dart/dartaotruntime_product');
    final size = (await file.length());
    // Same size, so only the file's times tell it apart.
    await file.writeAsString('x' * size);
    await expectLater(BytecodeHost.open(directory), rejects('changed since'));
  });

  test('a checked file that did not change is not read again', () async {
    directory = await Directory('${cache.path}/sdk').create(recursive: true);
    final file = await File('${directory.path}/compiler').writeAsString('x');
    final stat = await file.stat();
    final where = File('${cache.path}/cache/other.json');
    final list = await VerifiedFiles.load(where);
    const hash =
        '0000000000000000000000000000000000000000000000000000000000000000';
    expect(list.matches(file.path, stat, hash), isFalse);
    list.remember(file.path, stat, hash);
    expect(list.matches(file.path, stat, hash), isTrue);
    expect(list.matches(file.path, stat, hash.replaceFirst('0', '1')), isFalse);
    await list.save();
    final again = await VerifiedFiles.load(where);
    expect(again.matches(file.path, stat, hash), isTrue);
  });

  test('a changed compiler file is refused', () async {
    directory = await hostFixture();
    await File(
      '${directory.path}/dart/dartaotruntime_product',
    ).writeAsString('swapped');
    await expectLater(BytecodeHost.open(directory), rejects('changed since'));
  });

  test('a changed host description or interface is refused', () async {
    directory = await hostFixture();
    await File('${directory.path}/host-no-aot.dill').writeAsString('other');
    await expectLater(
      BytecodeHost.open(directory),
      rejects('host description'),
    );
    await File('${directory.path}/host-no-aot.dill').writeAsString('host');
    await File(
      '${directory.path}/sources/dynamic_interface.yaml',
    ).writeAsString('callable: [x]');
    await expectLater(BytecodeHost.open(directory), rejects('interface'));
  });

  test('the host knows its native plugins and native packages', () async {
    directory = await hostFixture(
      bundled: {'get': '4.7.3', 'camera': '0.12.0'},
      native: {'camera'},
      iosPlugins: {'camera_avfoundation': '0.10.3'},
    );
    final host = await BytecodeHost.open(directory);
    expect(host.nativePackages, ['camera']);
    expect(host.plugins.platforms['ios'], {'camera_avfoundation': '0.10.3'});
  });

  test('a host without a plugin list is refused', () async {
    directory = await hostFixture();
    final report = File('${directory.path}/report.json');
    final json = jsonDecode(await report.readAsString()) as Map;
    json.remove('nativePlugins');
    await report.writeAsString(jsonEncode(json));
    await expectLater(BytecodeHost.open(directory), rejects('native plugins'));
  });

  test('the module compiler is the one the host names', () async {
    directory = await hostFixture();
    final host = await BytecodeHost.open(directory);
    expect(
      host.moduleCompiler.path,
      endsWith('dart2bytecode_modules.snapshot'),
    );
  });

  test('a host prepared without the module compiler is refused', () async {
    directory = await hostFixture();
    final report = File('${directory.path}/report.json');
    final json = jsonDecode(await report.readAsString()) as Map;
    json.remove('moduleCompiler');
    await report.writeAsString(jsonEncode(json));
    await expectLater(BytecodeHost.open(directory), rejects('incomplete'));
  });

  test('a missing file is named', () async {
    directory = await hostFixture();
    await File('${directory.path}/packages.json').delete();
    await expectLater(
      BytecodeHost.open(directory),
      rejects('package configuration'),
    );
  });

  test('a host without the compatibility profile is refused', () async {
    directory = await hostFixture(compatibility: false);
    await expectLater(
      BytecodeHost.open(directory),
      rejects('compatibility profile'),
    );
  });

  test('a folder without a report says what to pass', () async {
    directory = await Directory.systemTemp.createTemp('zapbird_host_');
    await expectLater(BytecodeHost.open(directory), rejects('report.json'));
  });

  test('a compiler the report does not pin is refused', () async {
    directory = await hostFixture();
    final report = File('${directory.path}/report.json');
    final json = jsonDecode(await report.readAsString()) as Map;
    (json['compilerArtifacts'] as Map).remove(
      '${directory.path}/dart2bytecode_modules.snapshot',
    );
    await report.writeAsString(jsonEncode(json));
    await expectLater(BytecodeHost.open(directory), rejects('does not pin'));
  });

  group('the platform of a host', () {
    test('is iOS unless the report says otherwise', () async {
      directory = await hostFixture();
      expect((await BytecodeHost.open(directory)).targetPlatform, 'ios');
    });

    test('can be Android', () async {
      directory = await hostFixture(targetPlatform: 'android');
      expect((await BytecodeHost.open(directory)).targetPlatform, 'android');
    });

    test('anything else is refused', () async {
      for (final bad in ['windows', 'IOS', '', 'ios ']) {
        directory = await hostFixture(targetPlatform: bad);
        await expectLater(
          BytecodeHost.open(directory),
          throwsA(isA<BytecodeHostException>()),
          reason: bad,
        );
      }
    });
  });

  group('module check', () {
    test(
      'a host prepared with it names the files and the command line',
      () async {
        directory = await hostFixture(moduleCheck: true);
        final host = await BytecodeHost.open(directory);
        final check = host.moduleCheck!;
        expect(check.host.path, endsWith('validator/module-check'));
        expect(check.arguments(['/a', '/b']), [
          check.engine.path,
          check.assets.path,
          check.icu.path,
          check.snapshot.path,
          '/a',
          '/b',
        ]);
      },
    );
    test('a host prepared without it has none, so nothing patches', () async {
      directory = await hostFixture();
      expect((await BytecodeHost.open(directory)).moduleCheck, isNull);
    });
    test('a changed check file is refused', () async {
      directory = await hostFixture(moduleCheck: true);
      await File(
        '${directory.path}/validator/module-check',
      ).writeAsString('other');
      await expectLater(
        BytecodeHost.open(directory),
        throwsA(isA<BytecodeHostException>()),
      );
    });
  });
}
