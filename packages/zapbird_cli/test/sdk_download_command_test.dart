import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:test/test.dart';
import 'package:zapbird_cli/zapbird_cli.dart';
import 'package:zapbird_server/zapbird_server.dart';

void main() {
  late Directory work;
  late SdkStore store;
  late HttpServer server;
  late Uri base;
  late File archive;
  late String archiveSum;
  late String indexText;
  late String signature;
  late String publicKeyPath;
  final host = 'a' * 64;
  const computer = 'macos-arm64';

  Future<void> run(List<String> command) async {
    final r = await Process.run(command.first, command.skip(1).toList());
    expect(r.exitCode, 0, reason: '${r.stderr}');
  }

  setUp(() async {
    work = await Directory.systemTemp.createTemp('zapbird-dlcmd-');
    store = SdkStore(Directory('${work.path}/home/sdk'));
    const name = 'zapbird-sdk-1.0.0-aaaaaaaaaaaa';
    final folder = Directory('${work.path}/build/$name')
      ..createSync(recursive: true);
    File('${folder.path}/packages.json').writeAsStringSync('{}');
    File('${folder.path}/sdk.json').writeAsStringSync(
      jsonEncode({
        'schemaVersion': 1,
        'name': name,
        'version': '1.0.0',
        'host': host,
        'files': {
          'packages.json': sha256.convert(utf8.encode('{}')).toString(),
        },
      }),
    );
    archive = File('${work.path}/$name.tar.gz');
    await run(['tar', '-czf', archive.path, '-C', '${work.path}/build', name]);
    archiveSum = sha256.convert(archive.readAsBytesSync()).toString();

    await run([
      'openssl',
      'ecparam',
      '-name',
      'prime256v1',
      '-genkey',
      '-noout',
      '-out',
      '${work.path}/k.pem',
    ]);
    await run([
      'openssl',
      'ec',
      '-in',
      '${work.path}/k.pem',
      '-pubout',
      '-out',
      '${work.path}/pub.pem',
    ]);
    publicKeyPath = '${work.path}/pub.pem';

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    base = Uri.parse('http://127.0.0.1:${server.port}/');
    indexText = jsonEncode({
      'schemaVersion': 1,
      'sdks': [
        {
          'name': name,
          'version': '1.0.0',
          'host': host,
          'target': 'ios',
          'computer': computer,
          'url': 'sdk.tar.gz',
          'sha256': archiveSum,
          'size': archive.lengthSync(),
        },
      ],
    });
    File('${work.path}/index.json').writeAsStringSync(indexText);
    await run([
      'openssl',
      'dgst',
      '-sha256',
      '-sign',
      '${work.path}/k.pem',
      '-out',
      '${work.path}/index.sig',
      '${work.path}/index.json',
    ]);
    signature = base64.encode(File('${work.path}/index.sig').readAsBytesSync());
    server.listen((request) async {
      switch (request.uri.path) {
        case '/sdk.tar.gz':
          request.response.add(archive.readAsBytesSync());
        case '/sdk2.tar.gz':
          request.response.add(
            File('${work.path}/second.tar.gz').readAsBytesSync(),
          );
        case '/index.json':
          request.response.write(indexText);
        case '/index.json.sig':
          request.response.write(signature);
        default:
          request.response.statusCode = 404;
      }
      await request.response.close();
    });
  });
  tearDown(() async {
    await server.close(force: true);
    await work.delete(recursive: true);
  });

  Future<String> sdk(List<String> args, {Map<String, String> env = const {}}) =>
      runSdkCommand(
        args,
        store: store,
        environment: env,
        progress: (_) {},
        computer: computer,
        builtInKey: '',
      );

  Map<String, String> signed() => {'ZAPBIRD_SDK_KEY': publicKeyPath};

  test('a url needs its checksum', () async {
    await expectLater(
      sdk(['install', base.resolve('sdk.tar.gz').toString()]),
      throwsA(isA<ArgumentError>()),
    );
    expect(await store.list(), isEmpty);
  });

  test('a download with the wrong checksum installs nothing', () async {
    await expectLater(
      sdk([
        'install',
        base.resolve('sdk.tar.gz').toString(),
        '--sha256',
        'c' * 64,
      ]),
      throwsA(isA<SdkException>()),
    );
    expect(await store.list(), isEmpty);
    expect(
      Directory(
        '${work.path}/home/sdk',
      ).listSync().where((e) => e.path.contains('.download')),
      isEmpty,
    );
  });

  test('a download with the right checksum is unpacked and checked', () async {
    // The fake SDK has no runner host, so opening it fails after it was installed and checked.
    await expectLater(
      sdk([
        'install',
        base.resolve('sdk.tar.gz').toString(),
        '--sha256',
        archiveSum,
      ]),
      throwsA(isA<BytecodeHostException>()),
    );
    expect((await store.list()).single.host, host);
    expect(
      Directory(
        '${work.path}/home/sdk',
      ).listSync().where((e) => e.path.contains('.download')),
      isEmpty,
    );
  });

  test(
    'available lists what this computer can use, from a signed list',
    () async {
      final text = await sdk([
        'available',
        '--index',
        base.resolve('index.json').toString(),
      ], env: signed());
      expect(text, contains('zapbird-sdk-1.0.0-aaaaaaaaaaaa'));
      expect(text, contains('aaaaaaaaaaaa'));
      expect(text, contains('iOS'));
    },
  );

  test('a list changed after signing is not used', () async {
    indexText = indexText.replaceFirst('1.0.0', '9.9.9');
    await expectLater(
      sdk([
        'available',
        '--index',
        base.resolve('index.json').toString(),
      ], env: signed()),
      throwsA(
        isA<SdkException>().having(
          (e) => e.message,
          'message',
          contains('not signed'),
        ),
      ),
    );
  });

  test(
    'without a key the list is not trusted and the way out is said',
    () async {
      await expectLater(
        sdk(['available', '--index', base.resolve('index.json').toString()]),
        throwsA(
          isA<SdkException>().having(
            (e) => e.message,
            'message',
            contains('--sha256'),
          ),
        ),
      );
    },
  );

  test(
    'upgrade installs the newest SDK, then says there is nothing newer',
    () async {
      final index = ['--index', base.resolve('index.json').toString()];
      await expectLater(
        sdk(['upgrade', ...index], env: signed()),
        throwsA(isA<BytecodeHostException>()),
      );
      expect((await store.list()).single.host, host);
      expect(
        await sdk(['upgrade', ...index], env: signed()),
        startsWith('You have the newest SDK'),
      );
    },
  );

  test('install --build finds the runner build in the list', () async {
    await expectLater(
      sdk([
        'install',
        '--build',
        'aaaaaaaa',
        '--index',
        base.resolve('index.json').toString(),
      ], env: signed()),
      throwsA(isA<BytecodeHostException>()),
    );
    expect((await store.list()).single.host, host);
  });

  test(
    'install with no build takes the newest one for this computer',
    () async {
      await expectLater(
        sdk([
          'install',
          '--index',
          base.resolve('index.json').toString(),
        ], env: signed()),
        throwsA(isA<BytecodeHostException>()),
      );
      expect((await store.list()).single.host, host);
    },
  );

  test(
    'install with no build takes the newest one of each runner build',
    () async {
      // A second runner build (the Android runner) published after the first.
      const second = 'zapbird-sdk-1.0.0-bbbbbbbbbbbb';
      final folder = Directory('${work.path}/build2/$second')
        ..createSync(recursive: true);
      File('${folder.path}/packages.json').writeAsStringSync('{}');
      File('${folder.path}/sdk.json').writeAsStringSync(
        jsonEncode({
          'schemaVersion': 1,
          'name': second,
          'version': '1.0.0',
          'host': 'b' * 64,
          'files': {
            'packages.json': sha256.convert(utf8.encode('{}')).toString(),
          },
        }),
      );
      final other = File('${work.path}/second.tar.gz');
      await run([
        'tar',
        '-czf',
        other.path,
        '-C',
        '${work.path}/build2',
        second,
      ]);
      final entries = (jsonDecode(indexText) as Map)['sdks'] as List;
      entries.add({
        'name': second,
        'version': '1.0.0',
        'host': 'b' * 64,
        'target': 'android',
        'computer': computer,
        'url': 'sdk2.tar.gz',
        'sha256': sha256.convert(other.readAsBytesSync()).toString(),
        'size': other.lengthSync(),
      });
      indexText = jsonEncode({'schemaVersion': 1, 'sdks': entries});
      File('${work.path}/index.json').writeAsStringSync(indexText);
      await run([
        'openssl',
        'dgst',
        '-sha256',
        '-sign',
        '${work.path}/k.pem',
        '-out',
        '${work.path}/index.sig',
        '${work.path}/index.json',
      ]);
      signature = base64.encode(
        File('${work.path}/index.sig').readAsBytesSync(),
      );
      final index = ['--index', base.resolve('index.json').toString()];
      // The fake SDKs cannot be opened, so each install stops the command after it is unpacked.
      for (var i = 0; i < 2; i++) {
        await expectLater(
          sdk(['install', ...index], env: signed()),
          throwsA(isA<BytecodeHostException>()),
        );
      }
      expect((await store.list()).map((s) => s.host).toSet(), {host, 'b' * 64});
    },
  );

  test('a build that is not listed says what to do', () async {
    await expectLater(
      sdk([
        'install',
        '--build',
        'ffffffff',
        '--index',
        base.resolve('index.json').toString(),
      ], env: signed()),
      throwsA(
        isA<SdkException>().having(
          (e) => e.message,
          'message',
          contains('sdk available'),
        ),
      ),
    );
  });

  Future<void> publish(Map<String, Object?> changes, {String? key}) async {
    final index = jsonDecode(indexText) as Map<String, Object?>
      ..addAll(changes);
    indexText = jsonEncode(index);
    File('${work.path}/index.json').writeAsStringSync(indexText);
    await run([
      'openssl',
      'dgst',
      '-sha256',
      '-sign',
      key ?? '${work.path}/k.pem',
      '-out',
      '${work.path}/index.sig',
      '${work.path}/index.json',
    ]);
    signature = base64.encode(File('${work.path}/index.sig').readAsBytesSync());
  }

  final listAddress = () => base.resolve('index.json').toString();

  test('a list older than one already used is refused', () async {
    await publish({'serial': 200});
    await sdk(['available', '--index', listAddress()], env: signed());
    await publish({'serial': 100});
    await expectLater(
      sdk(['available', '--index', listAddress()], env: signed()),
      throwsA(
        isA<SdkException>().having(
          (e) => e.message,
          'message',
          contains('older'),
        ),
      ),
    );
    await publish({'serial': 300});
    expect(
      await sdk(['available', '--index', listAddress()], env: signed()),
      contains('zapbird-sdk'),
    );
  });

  test('a list without a serial still works', () async {
    expect(
      await sdk(['available', '--index', listAddress()], env: signed()),
      contains('zapbird-sdk'),
    );
  });

  test('a backup key can sign the list when the main one cannot', () async {
    await run([
      'openssl',
      'ecparam',
      '-name',
      'prime256v1',
      '-genkey',
      '-noout',
      '-out',
      '${work.path}/backup.pem',
    ]);
    await run([
      'openssl',
      'ec',
      '-in',
      '${work.path}/backup.pem',
      '-pubout',
      '-out',
      '${work.path}/backup-pub.pem',
    ]);
    await publish({'serial': 1}, key: '${work.path}/backup.pem');
    final text = await runSdkCommand(
      ['available', '--index', listAddress()],
      store: store,
      environment: const {},
      progress: (_) {},
      computer: computer,
      builtInKey: File(publicKeyPath).readAsStringSync(),
      backupKeys: [File('${work.path}/backup-pub.pem').readAsStringSync()],
    );
    expect(text, contains('zapbird-sdk'));
  });

  test('the list address can come from the environment', () async {
    final text = await sdk(
      ['available'],
      env: {
        ...signed(),
        'ZAPBIRD_SDK_INDEX': base.resolve('index.json').toString(),
      },
    );
    expect(text, contains('zapbird-sdk'));
  });
}
