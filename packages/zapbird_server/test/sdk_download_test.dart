import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:test/test.dart';
import 'package:zapbird_server/zapbird_server.dart';

void main() {
  late HttpServer server;
  late Directory folder;
  late Uri base;
  final body = List<int>.generate(300000, (i) => (i * 7) & 0xff);
  final good = sha256.convert(body).toString();

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('zapbird-dl-');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    base = Uri.parse('http://127.0.0.1:${server.port}/');
    server.listen((request) async {
      switch (request.uri.path) {
        case '/sdk.tar.gz':
          request.response.add(body);
        case '/hop':
          request.response.statusCode = 302;
          request.response.headers.set('location', '/sdk.tar.gz');
        case '/away':
          request.response.statusCode = 302;
          request.response.headers.set('location', 'http://example.com/x');
        case '/missing':
          request.response.statusCode = 404;
        case '/big':
          request.response.add(List.filled(5000, 1));
        default:
          request.response.write('{"schemaVersion":1,"sdks":[]}');
      }
      await request.response.close();
    });
  });
  tearDown(() async {
    await server.close(force: true);
    await folder.delete(recursive: true);
  });

  List<String> left() => [for (final e in folder.listSync()) e.path];

  test(
    'a file with the right checksum is kept and progress is reported',
    () async {
      var last = 0;
      final file = await SdkDownloader().file(
        base.resolve('sdk.tar.gz'),
        folder,
        sha256: good,
        progress: (received, total) => last = received,
      );
      expect(await file.readAsBytes(), body);
      expect(last, body.length);
    },
  );

  test('a redirect on this computer is followed', () async {
    final file = await SdkDownloader().file(
      base.resolve('hop'),
      folder,
      sha256: good,
    );
    expect(await file.length(), body.length);
  });

  test('a wrong checksum throws the file away', () async {
    await expectLater(
      SdkDownloader().file(
        base.resolve('sdk.tar.gz'),
        folder,
        sha256: 'a' * 64,
      ),
      throwsA(
        isA<SdkException>().having(
          (e) => e.message,
          'message',
          contains('checksum'),
        ),
      ),
    );
    expect(left(), isEmpty);
  });

  test('a file over the limit is stopped and removed', () async {
    await expectLater(
      SdkDownloader().file(
        base.resolve('big'),
        folder,
        sha256: good,
        maxBytes: 1000,
      ),
      throwsA(isA<SdkException>()),
    );
    expect(left(), isEmpty);
  });

  test('a redirect to plain http elsewhere is refused', () async {
    await expectLater(
      SdkDownloader().file(base.resolve('away'), folder, sha256: good),
      throwsA(
        isA<SdkException>().having(
          (e) => e.message,
          'message',
          contains('https'),
        ),
      ),
    );
  });

  test('an error status says which', () async {
    await expectLater(
      SdkDownloader().file(base.resolve('missing'), folder, sha256: good),
      throwsA(
        isA<SdkException>().having(
          (e) => e.message,
          'message',
          contains('404'),
        ),
      ),
    );
  });

  test('a checksum that is not hex is refused before downloading', () async {
    await expectLater(
      SdkDownloader().file(base.resolve('sdk.tar.gz'), folder, sha256: 'xyz'),
      throwsA(isA<SdkException>()),
    );
  });

  test('text is read within its limit', () async {
    final text = await SdkDownloader().text(base.resolve('index.json'));
    expect(text, contains('schemaVersion'));
    await expectLater(
      SdkDownloader().text(base.resolve('sdk.tar.gz'), maxBytes: 100),
      throwsA(isA<SdkException>()),
    );
  });

  group('the index', () {
    Map<String, Object?> entry([Map<String, Object?> change = const {}]) => {
      'name': 'zapbird-sdk-0.4.0-abc',
      'version': '0.4.0',
      'host': 'a' * 64,
      'target': 'ios',
      'computer': 'macos-arm64',
      'url': 'sdk/one.tar.gz',
      'sha256': 'b' * 64,
      'size': 1234,
      ...change,
    };
    String index(List<Map<String, Object?>> sdks) =>
        jsonEncode({'schemaVersion': 1, 'sdks': sdks});
    final at = Uri.parse('https://get.example.com/index.json');

    test('is read, with relative addresses made whole', () {
      final read = SdkIndex.parse(index([entry()]), at);
      expect(
        read.sdks.single.url.toString(),
        'https://get.example.com/sdk/one.tar.gz',
      );
      expect(read.sdks.single.version, '0.4.0');
    });

    test('lists the newest first for one kind of computer', () {
      final read = SdkIndex.parse(
        index([
          entry({'name': 'old', 'version': '0.3.0'}),
          entry({'name': 'intel', 'computer': 'macos-x64'}),
          entry({'name': 'new'}),
        ]),
        at,
      );
      expect(read.forComputer('macos-arm64').map((s) => s.name), [
        'new',
        'old',
      ]);
    });

    test('bad entries are refused', () {
      for (final change in [
        {'sha256': 'short'},
        {'host': 'zz'},
        {'target': 'windows'},
        {'size': -1},
        {'size': 'big'},
        {'name': '../evil'},
        {'url': 5},
      ]) {
        expect(
          () => SdkIndex.parse(index([entry(change)]), at),
          throwsA(isA<SdkException>()),
          reason: '$change',
        );
      }
      expect(() => SdkIndex.parse('nope', at), throwsA(isA<SdkException>()));
      expect(
        () => SdkIndex.parse('{"schemaVersion":2,"sdks":[]}', at),
        throwsA(isA<SdkException>()),
      );
    });
  });

  group('signatures', () {
    late Directory keys;
    late String publicKey;
    late String privatePath;
    var haveOpenssl = true;

    setUp(() async {
      keys = await Directory.systemTemp.createTemp('zapbird-keys-');
      privatePath = '${keys.path}/private.pem';
      try {
        final a = await Process.run('openssl', [
          'ecparam',
          '-name',
          'prime256v1',
          '-genkey',
          '-noout',
          '-out',
          privatePath,
        ]);
        final b = await Process.run('openssl', [
          'ec',
          '-in',
          privatePath,
          '-pubout',
          '-out',
          '${keys.path}/public.pem',
        ]);
        haveOpenssl = a.exitCode == 0 && b.exitCode == 0;
      } on ProcessException {
        haveOpenssl = false;
      }
      if (haveOpenssl)
        publicKey = await File('${keys.path}/public.pem').readAsString();
    });
    tearDown(() => keys.delete(recursive: true));

    Future<List<int>> sign(List<int> message) async {
      await File('${keys.path}/m').writeAsBytes(message);
      final r = await Process.run('openssl', [
        'dgst',
        '-sha256',
        '-sign',
        privatePath,
        '-out',
        '${keys.path}/s',
        '${keys.path}/m',
      ]);
      expect(r.exitCode, 0);
      return File('${keys.path}/s').readAsBytes();
    }

    test('the right message verifies and a changed one does not', () async {
      if (!haveOpenssl) markTestSkipped('openssl cannot make keys here');
      final message = utf8.encode('{"schemaVersion":1,"sdks":[]}');
      final signature = await sign(message);
      expect(
        await verifySignature(
          message: message,
          signature: signature,
          publicKeyPem: publicKey,
        ),
        isTrue,
      );
      expect(
        await verifySignature(
          message: utf8.encode('{"schemaVersion":1,"sdks":[1]}'),
          signature: signature,
          publicKeyPem: publicKey,
        ),
        isFalse,
      );
    });

    test('a signature from another key does not verify', () async {
      if (!haveOpenssl) markTestSkipped('openssl cannot make keys here');
      final message = utf8.encode('hello');
      final signature = await sign(message);
      final other = await Directory.systemTemp.createTemp('zapbird-other-');
      try {
        await Process.run('openssl', [
          'ecparam',
          '-name',
          'prime256v1',
          '-genkey',
          '-noout',
          '-out',
          '${other.path}/p.pem',
        ]);
        await Process.run('openssl', [
          'ec',
          '-in',
          '${other.path}/p.pem',
          '-pubout',
          '-out',
          '${other.path}/pub.pem',
        ]);
        expect(
          await verifySignature(
            message: message,
            signature: signature,
            publicKeyPem: await File('${other.path}/pub.pem').readAsString(),
          ),
          isFalse,
        );
      } finally {
        await other.delete(recursive: true);
      }
    });
  });
}
