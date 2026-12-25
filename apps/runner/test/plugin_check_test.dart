import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runner/kernel/plugin_check.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

NativePluginManifest plugins(Map<String, String> ios) =>
    NativePluginManifest.fromJson({
      'schemaVersion': 1,
      'platforms': {'ios': ios, 'android': <String, String>{}},
    });
KernelBundleManifest bundle(List<int> bytes, {bool include = true}) {
  final digest = (StreamingDigest()..add(bytes)).close();
  final files = [
    BundleFile.fromJson({
      'path': 'kernel_blob.bin',
      'digest': 'a' * 64,
      'size': 1,
    }),
    if (include)
      BundleFile.fromJson({
        'path': NativePluginManifest.bundlePath,
        'digest': digest,
        'size': bytes.length,
      }),
  ];
  return KernelBundleManifest.fromJson({
    'schemaVersion': 1,
    'digest': kernelBundleDigest(files),
    'runtime': kernelProfile.toJson(),
    'flutter': {'version': '3.41.7', 'engine': 'd' * 40, 'dart': '3.11.5'},
    'files': files.map((file) => file.toJson()).toList(),
  });
}

void main() {
  test(
    'matching plugins and projects without plugins pass before downloading code',
    () async {
      for (final required in [
        plugins({}),
        plugins({'camera': '1.0.0'}),
      ]) {
        final bytes = required.encode();
        final requested = <String>[];
        await checkNativePlugins(
          bundle(bytes),
          (file) {
            requested.add(file.path);
            return Stream.value(bytes);
          },
          platform: 'ios',
          available: plugins({'camera': '1.0.0'}),
        );
        expect(requested, [NativePluginManifest.bundlePath]);
      }
    },
  );
  test(
    'missing and mismatched plugins explain the custom runner requirement',
    () async {
      final bytes = plugins({'camera': '1.0.0'}).encode();
      for (final available in [
        plugins({}),
        plugins({'camera': '2.0.0'}),
      ]) {
        await expectLater(
          checkNativePlugins(
            bundle(bytes),
            (_) => Stream.value(bytes),
            platform: 'ios',
            available: available,
          ),
          throwsA(
            isA<NativePluginException>().having(
              (e) => e.message,
              'message',
              contains('custom Zapbird runner'),
            ),
          ),
        );
      }
    },
  );
  test('missing metadata from an old server requests an update', () async {
    final bytes = plugins({}).encode();
    await expectLater(
      checkNativePlugins(
        bundle(bytes, include: false),
        (_) => Stream.value(bytes),
        platform: 'ios',
      ),
      throwsA(isA<NativePluginException>()),
    );
  });
  test(
    'corrupt, truncated, oversized and trailing bytes are refused',
    () async {
      final bytes = plugins({}).encode();
      for (final delivered in [
        <int>[1, ...bytes.skip(1)],
        bytes.sublist(1),
        [...bytes, 32],
      ]) {
        await expectLater(
          checkNativePlugins(
            bundle(bytes),
            (_) => Stream.value(delivered),
            platform: 'ios',
          ),
          throwsA(isA<NativePluginException>()),
        );
      }
      final large = List.filled(NativePluginManifest.maxBytes + 1, 32);
      await expectLater(
        checkNativePlugins(
          bundle(large),
          (_) => Stream.value(large),
          platform: 'ios',
        ),
        throwsA(isA<NativePluginException>()),
      );
    },
  );
  test('unknown metadata formats ask for a coordinated update', () async {
    final invalid = <int>[123, 125];
    await expectLater(
      checkNativePlugins(
        bundle(invalid),
        (_) => Stream.value(invalid),
        platform: 'ios',
      ),
      throwsA(
        isA<NativePluginException>().having(
          (e) => e.message,
          'message',
          contains('Update both'),
        ),
      ),
    );
  });
}
