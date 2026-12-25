import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

NativePluginManifest manifest(
  Map<String, String> ios, [
  Map<String, String> android = const {},
]) => NativePluginManifest.fromJson({
  'schemaVersion': 1,
  'platforms': {'ios': ios, 'android': android},
});
void main() {
  test('round trips and compares the selected platform only', () {
    final required = manifest(
      {'camera_avfoundation': '1.0.0'},
      {'camera_android': '2.0.0'},
    );
    final decoded = NativePluginManifest.decode(required.encode());
    expect(
      decoded.incompatibilities(
        manifest({'camera_avfoundation': '1.0.0'}),
        'ios',
      ),
      isEmpty,
    );
    expect(
      decoded.incompatibilities(manifest({}), 'android').single,
      contains('not bundled'),
    );
    expect(manifest({}).incompatibilities(manifest({}), 'ios'), isEmpty);
    expect(
      decoded
          .incompatibilities(manifest({'camera_avfoundation': '1.0.1'}), 'ios')
          .single,
      contains('runner: 1.0.1'),
    );
  });
  test('closed schemas, names, versions and limits are enforced', () {
    for (final invalid in [
      {
        'schemaVersion': 2,
        'platforms': {'ios': <String, String>{}, 'android': <String, String>{}},
      },
      {
        'schemaVersion': 1,
        'platforms': {
          'ios': <String, String>{},
          'android': <String, String>{},
          'web': <String, String>{},
        },
      },
      {
        'schemaVersion': 1,
        'platforms': {
          'ios': {'../private': '1.0.0'},
          'android': <String, String>{},
        },
      },
      {
        'schemaVersion': 1,
        'platforms': {
          'ios': {'camera': '^1.0.0'},
          'android': <String, String>{},
        },
      },
      {
        'schemaVersion': 1,
        'platforms': {
          'ios': {
            for (
              var i = 0;
              i <= NativePluginManifest.maxPluginsPerPlatform;
              i++
            )
              'plugin_$i': '1.0.0',
          },
          'android': <String, String>{},
        },
      },
    ]) {
      expect(
        () => NativePluginManifest.fromJson(invalid),
        throwsA(isA<ContractException>()),
      );
    }
    expect(
      () => NativePluginManifest.decode(
        List.filled(NativePluginManifest.maxBytes + 1, 32),
      ),
      throwsA(isA<ContractException>()),
    );
    expect(
      () => manifest({'camera': '1.0.0'}).platforms['ios']!['camera'] = '2.0.0',
      throwsUnsupportedError,
    );
  });

  test('a runner with many plugins is accepted, up to a limit', () {
    Map<String, Object?> manifest(int count) => {
      'schemaVersion': 1,
      'platforms': {
        'ios': {for (var i = 0; i < count; i++) 'plugin_$i': '1.0.0'},
        'android': <String, String>{},
      },
    };
    expect(
      NativePluginManifest.fromJson(manifest(120)).platforms['ios'],
      hasLength(120),
    );
    expect(
      () => NativePluginManifest.fromJson(
        manifest(NativePluginManifest.maxPluginsPerPlatform + 1),
      ),
      throwsA(isA<ContractException>()),
    );
  });
}
