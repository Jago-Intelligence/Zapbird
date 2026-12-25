import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runner/kernel/version_check.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

KernelBundleManifest manifest(String dart) => KernelBundleManifest.fromJson({
  'schemaVersion': 1,
  'digest': kernelBundleDigest([
    BundleFile.fromJson({
      'path': 'kernel_blob.bin',
      'digest': 'a' * 64,
      'size': 1,
    }),
  ]),
  'runtime': kernelProfile.toJson(),
  'flutter': {'version': '3.45.0', 'engine': 'b' * 40, 'dart': dart},
  'files': [
    {'path': 'kernel_blob.bin', 'digest': 'a' * 64, 'size': 1},
  ],
});

void main() {
  test('matching SDK and engine versions are accepted', () {
    expect(
      versionMismatch(
        runnerDartVersion: '3.11.5',
        runnerFlutterVersion: '3.45.0',
        runnerEngineRevision: 'b' * 40,
        manifest: manifest('3.11.5'),
      ),
      isNull,
    );
  });

  test('a different Dart version is refused with both versions named', () {
    final message = versionMismatch(
      runnerDartVersion: '3.11.5',
      runnerFlutterVersion: '3.45.0',
      runnerEngineRevision: 'b' * 40,
      manifest: manifest('3.12.0'),
    );
    expect(message, contains('Flutter 3.45.0'));
    expect(message, contains('Dart 3.12.0'));
    expect(message, contains('Dart 3.11.5'));
    expect(message, contains('Rebuild the app'));
  });

  test('the short engine revision supplied by Flutter is accepted', () {
    expect(
      versionMismatch(
        runnerDartVersion: '3.11.5',
        runnerFlutterVersion: '3.45.0',
        runnerEngineRevision: 'b' * 10,
        manifest: manifest('3.11.5'),
      ),
      isNull,
    );
  });

  test('matching Dart does not allow a different or unknown SDK identity', () {
    for (final (flutter, engine) in [
      ('3.45.1', 'b' * 40),
      ('3.45.0', 'c' * 40),
      ('', 'b' * 40),
      ('3.45.0', ''),
      ('3.45.0', 'b'),
      ('3.45.0', 'unknown'),
    ]) {
      expect(
        versionMismatch(
          runnerDartVersion: '3.11.5',
          runnerFlutterVersion: flutter,
          runnerEngineRevision: engine,
          manifest: manifest('3.11.5'),
        ),
        contains('Rebuild the app'),
        reason: '$flutter / $engine',
      );
    }
  });

  test('the Dart version is read from Platform.version', () {
    expect(
      dartVersionOf('3.11.5 (stable) (Wed Apr 15 2026) on "ios_arm64"'),
      '3.11.5',
    );
    expect(dartVersionOf('3.12.0-edge.1'), '3.12.0-edge.1');
  });
}
