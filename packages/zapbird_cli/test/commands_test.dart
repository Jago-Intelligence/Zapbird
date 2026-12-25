import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_cli/zapbird_cli.dart';
import 'package:zapbird_server/zapbird_server.dart';

final class _NoFlutter implements FlutterToolchain {
  @override
  Future<FlutterBuild> describe() async =>
      throw const FlutterCommandException('no flutter');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<SdkStore> _store({bool empty = false}) async {
  final root = await Directory.systemTemp.createTemp('zapbird-cmd-');
  addTearDown(() => root.delete(recursive: true));
  if (!empty) {
    final folder = Directory('${root.path}/sdk-a')..createSync();
    File('${folder.path}/sdk.json').writeAsStringSync(
      '{"schemaVersion":1,"name":"sdk-a","version":"1.0.0","host":"${'a' * 64}","files":{}}',
    );
  }
  return SdkStore(root);
}

void main() {
  late StringBuffer out;
  late StringBuffer err;
  late List<List<String>> started;

  Future<ZapbirdCli> cli({bool empty = false}) async {
    out = StringBuffer();
    err = StringBuffer();
    started = [];
    return ZapbirdCli(
      out: out,
      err: err,
      store: await _store(empty: empty),
      environment: const {},
      startServer: (args) async => started.add(args),
      toolchain: _NoFlutter(),
      currentDirectory: Directory.systemTemp,
    );
  }

  test('no arguments show the commands and the first steps', () async {
    final c = await cli();
    expect(await c.run([]), 0);
    final text = out.toString();
    for (final name in ['start', 'doctor', 'versions', 'sdk', 'help']) {
      expect(text, contains(name));
    }
    expect(text, contains('First time'));
  });

  test('--version prints the version', () async {
    final c = await cli();
    expect(await c.run(['--version']), 0);
    expect(out.toString(), 'zapbird $cliVersion\n');
  });

  test('every command has help, by help or by --help', () async {
    for (final name in ['start', 'doctor', 'versions', 'sdk']) {
      final c = await cli();
      expect(await c.run(['help', name]), 0);
      final first = out.toString();
      expect(first, contains('zapbird $name'));
      final d = await cli();
      expect(await d.run([name, '--help']), 0);
      expect(out.toString(), first);
    }
  });

  test('help for start names the QR options and the 24 hours', () async {
    final c = await cli();
    await c.run(['help', 'start']);
    expect(out.toString(), allOf(contains('--qr-hours'), contains('24 hours')));
    expect(out.toString(), contains('--single-use-qr'));
  });

  test('a mistyped command is named and a near one is suggested', () async {
    final c = await cli();
    expect(await c.run(['strat']), 64);
    expect(err.toString(), allOf(contains('"strat"'), contains('"start"')));
    expect(out.toString(), isEmpty);
  });

  test('a command that is nothing like one says so without a guess', () async {
    final c = await cli();
    expect(await c.run(['zzzzzzzz']), 64);
    expect(err.toString(), isNot(contains('Did you mean')));
  });

  test('start uses an installed SDK as bytecode and says so', () async {
    final c = await cli();
    expect(await c.run(['start', '--project', 'x']), 0);
    final args = started.single;
    expect(args, containsAllInOrder(['--runtime', 'bytecode']));
    expect(args, contains('--host-sdk'));
    expect(out.toString(), contains('sdk-a'));
  });

  test(
    'start without an SDK uses full Flutter and tells how to get the fast mode',
    () async {
      final c = await cli(empty: true);
      expect(await c.run(['start']), 0);
      expect(started.single, isNot(contains('--runtime')));
      expect(out.toString(), contains('zapbird sdk install'));
    },
  );

  test('start leaves a named runtime alone', () async {
    final c = await cli();
    await c.run(['start', '--runtime', 'kernel']);
    expect(started.single, ['--runtime', 'kernel']);
  });

  test('versions lists the tool, a missing Flutter and the SDKs', () async {
    final c = await cli();
    expect(await c.run(['versions']), 0);
    final text = out.toString();
    expect(text, contains('zapbird  $cliVersion'));
    expect(text, contains('Flutter     not found'));
    expect(text, contains('sdk-a'));
    expect(text, contains('aaaaaaaaaaaa'));
  });

  test('versions without an SDK says how to install one', () async {
    final c = await cli(empty: true);
    await c.run(['versions']);
    expect(out.toString(), contains('zapbird sdk install'));
  });

  test('versions refuses an option it does not know', () async {
    final c = await cli();
    expect(await c.run(['versions', '--bogus', 'x']), 64);
  });

  test('doctor --fix needs the bytecode SDK', () async {
    final c = await cli(empty: true);
    expect(await c.run(['doctor', '--fix']), 64);
    expect(err.toString(), contains('bytecode runner SDK'));
  });

  test('sdk list prints the installed SDK', () async {
    final c = await cli();
    expect(await c.run(['sdk', 'list']), 0);
    expect(out.toString(), contains('sdk-a'));
  });

  group('several SDKs', () {
    late Directory root;
    Future<ZapbirdCli> two() async {
      out = StringBuffer();
      err = StringBuffer();
      started = [];
      root = await Directory.systemTemp.createTemp('zapbird-two-');
      addTearDown(() => root.delete(recursive: true));
      for (final (name, host) in [('sdk-a', 'a'), ('sdk-b', 'b')]) {
        final folder = Directory('${root.path}/$name')..createSync();
        File('${folder.path}/sdk.json').writeAsStringSync(
          '{"schemaVersion":1,"name":"$name","version":"1.0.0","host":"${host * 64}","files":{}}',
        );
      }
      return ZapbirdCli(
        out: out,
        err: err,
        store: SdkStore(root),
        environment: const {},
        startServer: (args) async => started.add(args),
        toolchain: _NoFlutter(),
        currentDirectory: Directory.systemTemp,
      );
    }

    test(
      'the newest version is chosen even when every file has the same time',
      () async {
        out = StringBuffer();
        err = StringBuffer();
        started = [];
        final versions = await Directory.systemTemp.createTemp('zapbird-ver-');
        addTearDown(() => versions.delete(recursive: true));
        final same = DateTime.utc(1970);
        for (final (name, version, host) in [
          // The oldest is first by name, as patch 6 was for you: the first in the list must not win.
          ('sdk-a', '0.5.0-patch6', '6'),
          ('sdk-b', '0.5.0-patch10', '1'),
          ('sdk-c', '0.5.0-patch9', '9'),
          ('sdk-d', '0.5.0-patch7', '7'),
        ]) {
          final folder = Directory('${versions.path}/$name')..createSync();
          final file = File('${folder.path}/sdk.json')
            ..writeAsStringSync(
              '{"schemaVersion":1,"name":"$name","version":"$version","host":"${host * 64}","files":{}}',
            );
          file.setLastModifiedSync(same);
        }
        final c = ZapbirdCli(
          out: out,
          err: err,
          store: SdkStore(versions),
          environment: const {},
          startServer: (args) async => started.add(args),
          toolchain: _NoFlutter(),
          currentDirectory: Directory.systemTemp,
        );
        expect(await c.run(['start']), 0);
        final args = started.single;
        expect(args[args.indexOf('--host-sdk') + 1], endsWith('sdk-b'));
      },
    );

    test('start uses the SDK installed last and says it can switch', () async {
      final c = await two();
      final b = File('${root.path}/sdk-b/sdk.json');
      b.setLastModifiedSync(DateTime.now().add(const Duration(minutes: 1)));
      expect(await c.run(['start']), 0);
      final args = started.single;
      expect(args[args.indexOf('--host-sdk') + 1], endsWith('sdk-b'));
      expect(args, containsAllInOrder(['--runtime', 'bytecode']));
      expect(out.toString(), contains('switches to it'));
    });

    test('start uses the SDK the phone matched last', () async {
      final c = await two();
      File(
        '${root.path}/sdk-b/sdk.json',
      ).setLastModifiedSync(DateTime.now().add(const Duration(minutes: 1)));
      File('${root.path}/.last-runner').writeAsStringSync('a' * 64);
      expect(await c.run(['start']), 0);
      final args = started.single;
      expect(args[args.indexOf('--host-sdk') + 1], endsWith('sdk-a'));
    });

    test(
      'of two SDKs for the phone\'s build, the newer version is used',
      () async {
        final c = await two();
        // Same runner build as sdk-a, and later in name order, as 1.0.2 is after
        // 1.0.1.
        Directory('${root.path}/sdk-c').createSync();
        File('${root.path}/sdk-c/sdk.json').writeAsStringSync(
          '{"schemaVersion":1,"name":"sdk-c","version":"1.0.1","host":"${'a' * 64}","files":{}}',
        );
        File('${root.path}/.last-runner').writeAsStringSync('a' * 64);
        expect(await c.run(['start']), 0);
        final args = started.single;
        expect(args[args.indexOf('--host-sdk') + 1], endsWith('sdk-c'));
      },
    );

    test('--sdk is remembered for the next start', () async {
      final c = await two();
      await c.run(['start', '--sdk', 'aaaa']);
      expect(File('${root.path}/.last-runner').readAsStringSync(), 'a' * 64);
    });

    test('--sdk picks one by runner build', () async {
      final c = await two();
      expect(await c.run(['start', '--sdk', 'bbbb']), 0);
      final args = started.single;
      expect(args, isNot(contains('--sdk')));
      expect(args[args.indexOf('--host-sdk') + 1], endsWith('sdk-b'));
      expect(args, containsAllInOrder(['--runtime', 'bytecode']));
    });

    test('--sdk with an unknown name says what is installed', () async {
      final c = await two();
      expect(await c.run(['start', '--sdk', 'zzzz']), 1);
      expect(err.toString(), contains('sdk-a'));
    });
  });

  test('help install walks through every step', () async {
    final c = await cli();
    expect(await c.run(['help', 'install']), 0);
    final text = out.toString();
    for (final part in [
      'sh bin/install',
      'zapbird sdk install',
      'zapbird doctor --fix',
      'zapbird start',
      'TestFlight',
    ]) {
      expect(text, contains(part));
    }
  });

  test('help security tells the truth about the QR code', () async {
    final c = await cli();
    expect(await c.run(['help', 'security']), 0);
    expect(
      out.toString(),
      allOf(
        contains('24 hours'),
        contains('--single-use-qr'),
        contains('hidden'),
      ),
    );
  });

  test('a bad option is a usage error with a hint', () async {
    final c = await cli();
    expect(await c.run(['start', '--nonsense', 'x']), 64);
    expect(err.toString(), contains('zapbird --help'));
  });
}
