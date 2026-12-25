import 'dart:convert';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

Map<String, Object?> manifest({List<Map<String, Object?>>? files}) => {
  'schemaVersion': 1,
  'digest': 'a' * 64,
  'files':
      files ??
      [file('assets/logo.png', 'b', 10), file('AssetManifest.bin', 'c', 4)],
};

Map<String, Object?> file(String path, String digest, int size) => {
  'path': path,
  'digest': digest * 64,
  'size': size,
};

void main() {
  final rejects = throwsA(isA<ContractException>());

  test('a manifest round-trips', () {
    final input = manifest();
    final decoded = AssetBundleManifest.decode(utf8.encode(jsonEncode(input)));
    expect(decoded.toJson(), input);
    expect(decoded.files.map((f) => f.path), [
      'assets/logo.png',
      'AssetManifest.bin',
    ]);
    expect(decoded.file('b' * 64)!.path, 'assets/logo.png');
    expect(decoded.file('d' * 64), isNull);
  });

  test('an empty bundle is allowed', () {
    expect(AssetBundleManifest.fromJson(manifest(files: [])).files, isEmpty);
  });

  test('paths cannot leave the bundle', () {
    for (final path in ['../x', '/etc/passwd', 'a//b', 'a\\b', '']) {
      expect(
        () =>
            AssetBundleManifest.fromJson(manifest(files: [file(path, 'b', 1)])),
        rejects,
        reason: path,
      );
    }
  });

  test('a path cannot appear twice', () {
    expect(
      () => AssetBundleManifest.fromJson(
        manifest(files: [file('a.png', 'b', 1), file('a.png', 'c', 1)]),
      ),
      rejects,
    );
  });

  test('the bundle has size and count limits', () {
    expect(
      () => AssetBundleManifest.fromJson(
        manifest(files: [file('a.bin', 'b', ProtocolLimits.maxAssetBytes + 1)]),
      ),
      rejects,
    );
    expect(
      () => AssetBundleManifest.fromJson(
        manifest(
          files: [
            for (var i = 0; i <= ProtocolLimits.maxAssetFiles; i++)
              file('f$i.bin', 'b', 1),
          ],
        ),
      ),
      rejects,
    );
  });

  test('unknown fields and bad digests are rejected', () {
    expect(
      () => AssetBundleManifest.fromJson({...manifest(), 'extra': 1}),
      rejects,
    );
    expect(
      () => AssetBundleManifest.fromJson({...manifest(), 'digest': 'nope'}),
      rejects,
    );
    expect(
      () => AssetBundleManifest.fromJson({...manifest(), 'schemaVersion': 2}),
      rejects,
    );
  });
}
