import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:test/test.dart';
import 'package:zapbird_cli/zapbird_cli.dart';

void main() {
  late Directory folder;
  late File program;
  final newBytes = utf8.encode('new program');
  final newSum = sha256.convert(newBytes).toString();
  const base = 'https://example.test/cli';
  final releaseUrl = '$base/releases/abc/zapbird-macos-arm64';

  Map<String, List<int>> served({String? version = '0.3.0', String? sum}) => {
    '$base/releases.json': utf8.encode(
      jsonEncode({
        'macos-arm64': {
          'url': releaseUrl,
          'sha256': sum ?? newSum,
          'version': ?version,
        },
      }),
    ),
    releaseUrl: newBytes,
    '$releaseUrl.sig': utf8.encode(base64.encode([1, 2, 3])),
  };

  SelfUpdate make(
    Map<String, List<int>> files, {
    String version = '0.2.0',
    bool signed = true,
    String? path,
  }) => SelfUpdate(
    baseUrl: base,
    platform: 'macos-arm64',
    executable: path ?? program.path,
    version: version,
    publicKeys: const ['key'],
    fetch: (url, timeout) async {
      final found = files[url.toString()];
      if (found == null) throw HttpException('404 $url');
      return found;
    },
    verify: (message, signature, key) async => signed,
  );

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('zapbird_update_');
    program = File('${folder.path}/zapbird')..writeAsStringSync('old program');
  });
  tearDown(() => folder.delete(recursive: true));

  test('versions compare as numbers', () {
    expect(compareVersions('0.2.0', '0.10.0'), lessThan(0));
    expect(compareVersions('1.0.0', '1.0'), 0);
    expect(compareVersions('2.0.0', '1.9.9'), greaterThan(0));
  });

  test('the platform name matches the published names', () {
    expect(
      platformKey(),
      matches(RegExp(r'^(macos|windows|linux)-(arm64|x64)$')),
    );
  });

  test('a newer release is found for this computer', () async {
    final update = make(served());
    final release = (await update.latest())!;
    expect(release.version, '0.3.0');
    expect(update.isNewer(release), isTrue);
    expect(make(served(), version: '0.3.0').isNewer(release), isFalse);
  });

  test('nothing published for this computer gives null', () async {
    final update = SelfUpdate(
      baseUrl: base,
      platform: 'linux-x64',
      version: '0.2.0',
      fetch: (url, timeout) async => served()['$base/releases.json']!,
    );
    expect(await update.latest(), isNull);
  });

  test('a release with no version is compared by checksum', () async {
    final update = make(served(version: null));
    final release = (await update.latest())!;
    expect(update.isNewer(release, ownDigest: 'other'), isTrue);
    expect(update.isNewer(release, ownDigest: newSum), isFalse);
  });

  test(
    'install replaces the program when checksum and signature hold',
    () async {
      final update = make(served());
      await update.install((await update.latest())!);
      expect(program.readAsStringSync(), 'new program');
      expect(File('${program.path}.new').existsSync(), isFalse);
    },
  );

  test('a wrong checksum changes nothing', () async {
    final update = make(served(sum: 'f' * 64));
    await expectLater(
      update.install((await update.latest())!),
      throwsA(isA<SelfUpdateException>()),
    );
    expect(program.readAsStringSync(), 'old program');
  });

  test('a signature that does not verify changes nothing', () async {
    final update = make(served(), signed: false);
    await expectLater(
      update.install((await update.latest())!),
      throwsA(
        isA<SelfUpdateException>().having(
          (e) => e.message,
          'message',
          contains('not signed by the publisher'),
        ),
      ),
    );
    expect(program.readAsStringSync(), 'old program');
  });

  test('a copy a package manager owns is left to it', () {
    expect(
      managedElsewhere('/opt/homebrew/Cellar/zapbird/0.2.0/bin/zapbird'),
      contains('brew upgrade'),
    );
    expect(
      managedElsewhere(r'C:\Users\me\scoop\apps\zapbird\current\zapbird.exe'),
      contains('scoop update'),
    );
    expect(
      managedElsewhere('/usr/local/bin/dart'),
      contains('not an installed'),
    );
    expect(managedElsewhere('/home/me/.zapbird/bin/zapbird'), isNull);
    expect(managedElsewhere(r'C:\Users\me\.zapbird\bin\zapbird.exe'), isNull);
  });

  group('update notice', () {
    late File state;
    var clock = DateTime(2026, 11, 18, 12);
    setUp(() => state = File('${folder.path}/home/update-check.json'));

    test(
      'says a newer version exists, then stays quiet until tomorrow',
      () async {
        var fetches = 0;
        final files = served();
        final update = SelfUpdate(
          baseUrl: base,
          platform: 'macos-arm64',
          version: '0.2.0',
          fetch: (url, timeout) async {
            fetches++;
            return files[url.toString()]!;
          },
        );
        UpdateNotice notice() =>
            UpdateNotice(update: update, stateFile: state, now: () => clock);
        final first = await notice().message();
        expect(first, contains('0.2.0 -> 0.3.0'));
        expect(first, contains('zapbird upgrade'));
        expect(await notice().message(), contains('0.3.0'));
        expect(fetches, 1, reason: 'the second look used the saved answer');
        clock = clock.add(const Duration(hours: 25));
        await notice().message();
        expect(fetches, 2);
      },
    );

    test('is silent when up to date or offline', () async {
      final current = make(served(), version: '0.3.0');
      expect(
        await UpdateNotice(update: current, stateFile: state).message(),
        isNull,
      );
      final offline = SelfUpdate(
        baseUrl: base,
        platform: 'macos-arm64',
        version: '0.2.0',
        fetch: (url, timeout) async => throw const SocketException('offline'),
      );
      final other = File('${folder.path}/other.json');
      expect(
        await UpdateNotice(update: offline, stateFile: other).message(),
        isNull,
      );
    });
  });

  group('zapbird upgrade', () {
    test('--check reports a newer version and changes nothing', () async {
      final out = StringBuffer();
      final code = await ZapbirdCli(
        out: out,
        err: StringBuffer(),
        selfUpdate: make(served()),
      ).run(['upgrade', '--check']);
      expect(code, 0);
      expect(out.toString(), contains('0.2.0 -> 0.3.0'));
      expect(program.readAsStringSync(), 'old program');
    });

    test('replaces the program, then runs the new one for the SDK', () async {
      final out = StringBuffer();
      String? ran;
      List<String>? withArgs;
      final code = await ZapbirdCli(
        out: out,
        err: StringBuffer(),
        selfUpdate: make(served()),
        spawn: (exe, args) async {
          ran = exe;
          withArgs = args;
          return 0;
        },
      ).run(['upgrade']);
      expect(code, 0);
      expect(program.readAsStringSync(), 'new program');
      expect(ran, program.path);
      expect(withArgs, ['sdk', 'upgrade']);
      expect(out.toString(), contains('publisher signature'));
    });

    test('a bad download is refused and exits with an error', () async {
      final err = StringBuffer();
      final code = await ZapbirdCli(
        out: StringBuffer(),
        err: err,
        selfUpdate: make(served(), signed: false),
      ).run(['upgrade']);
      expect(code, 1);
      expect(err.toString(), contains('not signed by the publisher'));
      expect(program.readAsStringSync(), 'old program');
    });
  });
}
