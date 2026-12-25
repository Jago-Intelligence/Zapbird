import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_server/src/startup/local_address.dart';
import 'package:zapbird_server/zapbird_server.dart';

import 'support/bytecode_fixture.dart';

void main() {
  late Directory root;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('zapbird-doctor-');
    await Directory('${root.path}/lib').create();
    await File('${root.path}/lib/main.dart').writeAsString('void main() {}');
    await File('${root.path}/pubspec.yaml').writeAsString(
      'name: test_app\ndependencies:\n  flutter:\n    sdk: flutter\n',
    );
    await Directory('${root.path}/.dart_tool').create();
    await File(
      '${root.path}/.dart_tool/package_config.json',
    ).writeAsString('{"configVersion":2,"packages":[]}');
  });
  tearDown(() async => root.delete(recursive: true));
  Future<DevelopmentReport> inspect({
    List<String> flags = const [],
    bool sdk = true,
    bool tls = true,
    bool port = true,
    List<LocalAddress> addresses = const [LocalAddress('en0', '192.168.1.10')],
  }) => inspectDevelopmentEnvironment(
    ['--project', root.path, ...flags],
    addresses: () async => addresses,
    toolchain: _Toolchain(available: sdk),
    tls: () async {
      if (!tls) throw StateError('unavailable');
    },
    portCheck: (_, _) async {
      if (!port) throw const SocketException('occupied');
    },
  );
  test(
    'doctor selects a private LAN address and full Flutter by default',
    () async {
      final report = await inspect();
      expect(report.ready, isTrue);
      expect(report.options.kernel, isTrue);
      expect(report.options.address.address, '192.168.1.10');
      expect(
        report.checks
            .where((c) => c.level == CheckLevel.pass)
            .map((c) => c.name),
        containsAll([
          'Network',
          'Project',
          'Flutter SDK',
          'OpenSSL / TLS',
          'Server port',
        ]),
      );
    },
  );
  test(
    'a project asking for a newer Dart than the runner\'s is not ready',
    () async {
      final host = await hostFixture();
      addTearDown(() => host.delete(recursive: true));
      Future<DevelopmentReport> check() =>
          inspect(flags: ['--runtime', 'bytecode', '--host-sdk', host.path]);
      await File('${root.path}/pubspec.yaml').writeAsString(
        'name: test_app\nenvironment:\n  sdk: ^3.13.0\ndependencies:\n  flutter:\n    sdk: flutter\n',
      );
      var report = await check();
      final found = report.checks.firstWhere((c) => c.name == 'Dart version');
      expect(found.level, CheckLevel.fail);
      expect(found.message, contains('doctor --fix'));
      expect(report.ready, isFalse);
      await File('${root.path}/pubspec.yaml').writeAsString(
        'name: test_app\nenvironment:\n  sdk: ^3.11.0\ndependencies:\n  flutter:\n    sdk: flutter\n',
      );
      report = await check();
      expect(report.checks.any((c) => c.name == 'Dart version'), isFalse);
    },
  );
  test('a port held by a running Zapbird is a note that says so', () async {
    final identity = await TlsIdentity.generate('127.0.0.1');
    final held = await HttpServer.bindSecure(
      InternetAddress.loopbackIPv4,
      0,
      identity.context,
    );
    held.listen((request) => request.response.close());
    try {
      final report = await inspectDevelopmentEnvironment(
        [
          '--project',
          root.path,
          '--host',
          '127.0.0.1',
          '--port',
          '${held.port}',
        ],
        toolchain: _Toolchain(available: true),
        tls: () async {},
      );
      final check = report.checks.firstWhere((c) => c.name == 'Server port');
      expect(check.level, CheckLevel.warning);
      expect(check.message, contains('already running'));
      expect(report.ready, isTrue);
    } finally {
      await held.close(force: true);
    }
  });

  test('a port held by something else is still a failure', () async {
    final other = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    try {
      final report = await inspectDevelopmentEnvironment(
        [
          '--project',
          root.path,
          '--host',
          '127.0.0.1',
          '--port',
          '${other.port}',
        ],
        toolchain: _Toolchain(available: true),
        tls: () async {},
      );
      final check = report.checks.firstWhere((c) => c.name == 'Server port');
      expect(check.level, CheckLevel.fail);
      expect(report.ready, isFalse);
    } finally {
      await other.close();
    }
  });

  test('address selection excludes public, loopback and virtual networks', () {
    final selected = preferredAddresses(const [
      LocalAddress('utun0', '10.1.0.1'),
      LocalAddress('eth0', '8.8.8.8'),
      LocalAddress('en0', '127.0.0.1'),
      LocalAddress('en1', '10.0.0.8'),
      LocalAddress('en0', '192.168.1.10'),
    ]);
    expect(selected.map((a) => a.host), ['192.168.1.10', '10.0.0.8']);
  });
  test('a virtual machine network is tried after the real one', () {
    final selected = preferredAddresses(const [
      LocalAddress('Ethernet 2', '192.168.56.1'),
      LocalAddress('Ethernet 4', '192.168.0.153'),
    ]);
    expect(selected.map((a) => a.host), ['192.168.0.153', '192.168.56.1']);
  });
  test(
    'an explicit host is kept and multiple LAN choices produce guidance',
    () async {
      final explicit = await inspect(
        flags: ['--host', '127.0.0.1'],
        addresses: [],
      );
      expect(explicit.ready, isTrue);
      expect(explicit.options.address.isLoopback, isTrue);
      expect(explicit.checks.first.message, contains('computer-only'));
      final multiple = await inspect(
        addresses: const [
          LocalAddress('en0', '192.168.1.10'),
          LocalAddress('en1', '10.0.0.8'),
        ],
      );
      expect(
        multiple.checks.any((c) => c.message.contains('Other addresses:')),
        isTrue,
      );
    },
  );
  test(
    'missing SDK, TLS and occupied port all have actionable failures',
    () async {
      final report = await inspect(sdk: false, tls: false, port: false);
      expect(report.ready, isFalse);
      expect(report.failures, contains('--flutter'));
      expect(report.failures, contains('OpenSSL'));
      expect(report.failures, contains('--port'));
    },
  );
  test(
    'offline discovery does not silently advertise loopback to a phone',
    () async {
      final report = await inspect(addresses: []);
      expect(report.ready, isFalse);
      expect(report.failures, contains('Connect to Wi-Fi'));
      expect(report.checks.any((c) => c.name == 'Server port'), isFalse);
    },
  );
  test(
    'misspelled project and unresolved dependencies give specific fixes',
    () async {
      final missing = await inspect(flags: []);
      expect(missing.ready, isTrue);
      await File('${root.path}/.dart_tool/package_config.json').delete();
      final unresolved = await inspect();
      expect(unresolved.failures, contains('flutter pub get'));
      await root.delete(recursive: true);
      final nonexistent = await inspect();
      expect(nonexistent.failures, contains('spelling mistake'));
      await root.create();
    },
  );
  test(
    'port probe fails on an occupied port and releases a free one',
    () async {
      final occupied = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      try {
        await expectLater(
          checkPort(InternetAddress.loopbackIPv4, occupied.port),
          throwsA(isA<SocketException>()),
        );
        final port = occupied.port;
        await occupied.close();
        await checkPort(InternetAddress.loopbackIPv4, port);
        final reopened = await ServerSocket.bind(
          InternetAddress.loopbackIPv4,
          port,
        );
        await reopened.close();
      } finally {
        await occupied.close();
      }
    },
  );
}

class _Toolchain implements FlutterToolchain {
  _Toolchain({this.available = true});
  final bool available;
  @override
  Future<FlutterBuild> describe() async {
    if (!available) throw const FlutterCommandException('missing');
    return const FlutterBuild('3.41.7', 'test-engine', dartVersion: '3.11.5');
  }

  @override
  Future<void> buildBundle(Directory project, Directory output) async =>
      throw UnsupportedError('Doctor must not build or launch apps.');
}
