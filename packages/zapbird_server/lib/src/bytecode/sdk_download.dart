import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import '../openssl.dart';
import 'sdk_store.dart';

/// A runner SDK that can be downloaded.
final class SdkListing {
  const SdkListing({
    required this.name,
    required this.version,
    required this.host,
    required this.target,
    required this.computer,
    required this.url,
    required this.sha256,
    required this.size,
  });

  final String name;
  final String version;

  /// The runner build the SDK is for.
  final String host;

  /// `ios` or `android`.
  final String target;

  /// The kind of computer it runs on, such as `macos-arm64`.
  final String computer;
  final Uri url;
  final String sha256;
  final int size;

  Map<String, Object?> toJson() => {
    'name': name,
    'version': version,
    'host': host,
    'target': target,
    'computer': computer,
    'url': url.toString(),
    'sha256': sha256,
    'size': size,
  };
}

/// The list of downloadable SDKs a publisher keeps next to the archives.
final class SdkIndex {
  const SdkIndex(this.sdks, {this.serial});
  final List<SdkListing> sdks;

  /// Goes up with every publish. A copy that has seen a higher one refuses a
  /// lower, so an old signed list cannot be played back.
  final int? serial;

  static const maxBytes = 1024 * 1024;

  /// Reads an index. Relative addresses are taken from [base], the index's own address.
  static SdkIndex parse(String text, Uri base) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw const SdkException('The SDK index is not valid JSON.');
    }
    if (json is! Map ||
        json['schemaVersion'] != 1 ||
        json['sdks'] is! List ||
        (json['sdks'] as List).length > 500) {
      throw const SdkException('The SDK index is incomplete or too new.');
    }
    final serial = json['serial'];
    if (serial != null && (serial is! int || serial < 0)) {
      throw const SdkException('The SDK index has a bad "serial".');
    }
    final result = <SdkListing>[];
    for (final item in json['sdks'] as List) {
      if (item is! Map) throw const SdkException('The SDK index is invalid.');
      String field(String key, RegExp pattern) {
        final value = item[key];
        if (value is! String || !pattern.hasMatch(value)) {
          throw SdkException('The SDK index has a bad "$key".');
        }
        return value;
      }

      final size = item['size'];
      if (size is! int || size < 1 || size > SdkStore.maxArchiveBytes) {
        throw const SdkException('The SDK index has a bad "size".');
      }
      final url = base.resolve(field('url', RegExp(r'^[^\s]{1,500}$')));
      result.add(
        SdkListing(
          name: field('name', RegExp(r'^[a-z0-9][a-z0-9._-]{0,80}$')),
          version: field('version', RegExp(r'^[0-9A-Za-z.+_-]{1,40}$')),
          host: field('host', RegExp(r'^[a-f0-9]{64}$')),
          target: field('target', RegExp(r'^(ios|android)$')),
          computer: field('computer', RegExp(r'^[a-z0-9_-]{3,30}$')),
          url: url,
          sha256: field('sha256', RegExp(r'^[a-f0-9]{64}$')),
          size: size,
        ),
      );
    }
    return SdkIndex(result, serial: serial as int?);
  }

  /// The SDKs that run on [computer], the newest listed first.
  List<SdkListing> forComputer(String computer) => [
    for (final sdk in sdks.reversed)
      if (sdk.computer == computer) sdk,
  ];
}

/// The kind of computer this is, such as `macos-arm64`.
String thisComputer() {
  final os = Platform.operatingSystem;
  var arch = 'x64';
  if (!Platform.isWindows) {
    final result = Process.runSync('uname', ['-m']);
    final machine = '${result.stdout}'.trim();
    if (machine == 'arm64' || machine == 'aarch64') arch = 'arm64';
  }
  return '$os-$arch';
}

/// Downloads files for an SDK install. Only https is used, except for this
/// computer itself, and nothing is trusted until its hash has been checked.
final class SdkDownloader {
  SdkDownloader({HttpClient Function()? client})
    : _client = client ?? HttpClient.new;
  final HttpClient Function() _client;

  static bool _allowed(Uri url) =>
      url.scheme == 'https' ||
      (url.scheme == 'http' &&
          (url.host == 'localhost' ||
              url.host == '127.0.0.1' ||
              url.host == '::1'));

  Future<HttpClientResponse> _open(HttpClient client, Uri url) async {
    var target = url;
    for (var hop = 0; hop < 5; hop++) {
      if (!_allowed(target)) {
        throw SdkException('Only https addresses are used: $target');
      }
      final request = await client.getUrl(target);
      request.followRedirects = false;
      final response = await request.close();
      if (response.isRedirect) {
        final next = response.headers.value('location');
        await response.drain<void>();
        if (next == null) break;
        target = target.resolve(next);
        continue;
      }
      if (response.statusCode != 200) {
        await response.drain<void>();
        throw SdkException(
          'Download failed (${response.statusCode}) from $target.',
        );
      }
      return response;
    }
    throw SdkException('Too many redirects from $url.');
  }

  /// A small text file, such as the index.
  Future<String> text(Uri url, {int maxBytes = SdkIndex.maxBytes}) async {
    final client = _client()..connectionTimeout = const Duration(seconds: 15);
    try {
      final response = await _open(client, url);
      final bytes = <int>[];
      await for (final chunk in response.timeout(const Duration(seconds: 30))) {
        bytes.addAll(chunk);
        if (bytes.length > maxBytes) {
          throw const SdkException('A file is larger than it should be.');
        }
      }
      return utf8.decode(bytes);
    } on SocketException catch (error) {
      throw SdkException('Could not reach $url: ${error.message}');
    } finally {
      client.close(force: true);
    }
  }

  /// Saves [url] into [folder] and checks it has [sha256] and at most
  /// [maxBytes]. The file is deleted when anything is wrong.
  Future<File> file(
    Uri url,
    Directory folder, {
    required String sha256,
    int maxBytes = SdkStore.maxArchiveBytes,
    void Function(int received, int? total)? progress,
  }) async {
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(sha256)) {
      throw const SdkException('The checksum must be 64 hexadecimal digits.');
    }
    await folder.create(recursive: true);
    final target = File(
      '${folder.path}/.download-${DateTime.now().microsecondsSinceEpoch}.tar.gz',
    );
    final client = _client()..connectionTimeout = const Duration(seconds: 15);
    final sink = target.openWrite();
    final hash = _Digest();
    var received = 0;
    try {
      final response = await _open(client, url);
      final total = response.contentLength < 0 ? null : response.contentLength;
      if (total != null && total > maxBytes) {
        throw const SdkException('The file is larger than any SDK should be.');
      }
      await for (final chunk in response.timeout(const Duration(seconds: 60))) {
        received += chunk.length;
        if (received > maxBytes) {
          throw const SdkException(
            'The file is larger than any SDK should be.',
          );
        }
        hash.add(chunk);
        sink.add(chunk);
        progress?.call(received, total);
      }
      await sink.close();
      if (hash.close() != sha256) {
        throw const SdkException(
          'The download does not match its checksum, so it was thrown away. '
          'Try again, and check the checksum you were given.',
        );
      }
      return target;
    } on SocketException catch (error) {
      await _discard(sink, target);
      throw SdkException('Could not reach $url: ${error.message}');
    } on TimeoutException {
      await _discard(sink, target);
      throw const SdkException('The download stopped. Try again.');
    } catch (_) {
      await _discard(sink, target);
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _discard(IOSink sink, File target) async {
    try {
      await sink.close();
    } on Object {}
    if (await target.exists()) await target.delete();
  }
}

final class _Digest {
  // ignore: close_sinks
  final _out = _Capture();
  late final ByteConversionSink _sink = sha256.startChunkedConversion(_out);
  void add(List<int> chunk) => _sink.add(chunk);
  String close() {
    _sink.close();
    return _out.value.toString();
  }
}

final class _Capture implements Sink<Digest> {
  late Digest value;
  @override
  void add(Digest data) => value = data;
  @override
  void close() {}
}

/// Checks [signature] (ECDSA P-256 with SHA-256) over [message] against the
/// publisher's public key in [publicKeyPem], using the computer's OpenSSL.
Future<bool> verifySignature({
  required List<int> message,
  required List<int> signature,
  required String publicKeyPem,
}) async {
  final folder = await Directory.systemTemp.createTemp('zapbird-verify-');
  try {
    await File('${folder.path}/key.pem').writeAsString(publicKeyPem);
    await File('${folder.path}/message').writeAsBytes(message);
    await File('${folder.path}/signature').writeAsBytes(signature);
    final result = await Process.run(opensslCommand(), [
      'dgst',
      '-sha256',
      '-verify',
      '${folder.path}/key.pem',
      '-signature',
      '${folder.path}/signature',
      '${folder.path}/message',
    ]);
    return result.exitCode == 0;
  } on ProcessException {
    throw SdkException(
      'OpenSSL is needed to check the SDK list signature. ${opensslMissing()}',
    );
  } finally {
    await folder.delete(recursive: true);
  }
}
