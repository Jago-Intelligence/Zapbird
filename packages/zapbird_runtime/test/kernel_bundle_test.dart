import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

KernelBundleManifest manifest(
  List<Map<String, Object?>> files,
  String digest,
) => KernelBundleManifest.fromJson({
  'schemaVersion': 1,
  'digest': digest,
  'runtime': kernelProfile.toJson(),
  'flutter': {'version': '3.41.7', 'engine': 'd' * 40, 'dart': '3.11.5'},
  'files': files,
});

void main() {
  Map<String, Object?> file(String path, String digest, int size) => {
    'path': path,
    'digest': digest * 64,
    'size': size,
  };

  test('the bundle digest ignores file order and covers every field', () {
    final a = [file('kernel_blob.bin', 'a', 5), file('x/y.png', 'b', 1)];
    final digest = kernelBundleDigest(manifest(a, '0' * 64).files);
    expect(
      kernelBundleDigest(manifest(a.reversed.toList(), '0' * 64).files),
      digest,
    );
    for (final changed in [
      [file('kernel_blob.bin', 'a', 6), file('x/y.png', 'b', 1)],
      [file('kernel_blob.bin', 'c', 5), file('x/y.png', 'b', 1)],
      [file('kernel_blob.bin', 'a', 5), file('x/z.png', 'b', 1)],
    ]) {
      expect(
        kernelBundleDigest(manifest(changed, '0' * 64).files),
        isNot(digest),
      );
    }
  });

  test('a manifest is checked against the digest of its files', () {
    final files = [file('kernel_blob.bin', 'a', 5)];
    final good = kernelBundleDigest(manifest(files, '0' * 64).files);
    expect(kernelBundleDigestMatches(manifest(files, good)), isTrue);
    expect(kernelBundleDigestMatches(manifest(files, '1' * 64)), isFalse);
  });

  test('the kernel profile is distinct from the other runtimes', () {
    expect(kernelProfile.id, 'zapbird_kernel');
    expect(kernelProfile.matches(widgetProfile), isFalse);
    expect(kernelProfile.matches(applicationProfile), isFalse);
  });

  test('a streaming digest equals the digest of the whole content', () {
    final whole = sha256.convert(utf8.encode('hello world')).toString();
    final streaming = StreamingDigest()
      ..add(utf8.encode('hello '))
      ..add(utf8.encode('world'));
    expect(streaming.close(), whole);
    expect(streaming.close, throwsStateError);
  });
}
