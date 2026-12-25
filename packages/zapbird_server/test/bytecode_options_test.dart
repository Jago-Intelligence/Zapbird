import 'package:test/test.dart';
import 'package:zapbird_server/src/server_options.dart';

void main() {
  test('bytecode needs the host folder', () {
    expect(
      () => ServerOptions.parse(['--runtime', 'bytecode'], environment: {}),
      throwsA(
        isA<ArgumentError>().having(
          (e) => e.message,
          'message',
          contains('--host-sdk'),
        ),
      ),
    );
  });

  test('bytecode with a host folder is accepted', () {
    final options = ServerOptions.parse([
      '--runtime',
      'bytecode',
      '--host-sdk',
      '/hosts/one',
    ]);
    expect(options.bytecode, isTrue);
    expect(options.kernel, isFalse);
    expect(options.flutterApplication, isFalse);
    expect(options.hostSdk!.path, '/hosts/one');
  });

  test('the host folder can come from the environment', () {
    final options = ServerOptions.parse(
      ['--runtime', 'bytecode'],
      environment: {'ZAPBIRD_HOST_SDK': '/hosts/two'},
    );
    expect(options.hostSdk!.path, '/hosts/two');
  });

  test('the other runtimes have no host folder and refuse one', () {
    final options = ServerOptions.parse(<String>[]);
    expect(options.bytecode, isFalse);
    expect(options.hostSdk, isNull);
    expect(
      () => ServerOptions.parse(['--host-sdk', '/hosts/one']),
      throwsArgumentError,
    );
  });

  test('defines and the secrets switch are read', () {
    final options = ServerOptions.parse([
      '--runtime',
      'bytecode',
      '--host-sdk',
      '/h',
      '--dart-define',
      'A=1',
      '--dart-define',
      'B=2',
      '--dart-define-from-file',
      'keys.json',
      '--allow-secrets',
    ]);
    expect(options.defines, ['A=1', 'B=2']);
    expect(options.defineFile, 'keys.json');
    expect(options.allowSecrets, isTrue);
    final plain = ServerOptions.parse([
      '--runtime',
      'bytecode',
      '--host-sdk',
      '/h',
    ]);
    expect(plain.defines, isEmpty);
    expect(plain.defineFile, isNull);
    expect(plain.allowSecrets, isFalse);
  });

  test('other runtimes do not take defines', () {
    expect(
      () => ServerOptions.parse(['--dart-define', 'A=1']),
      throwsArgumentError,
    );
    expect(() => ServerOptions.parse(['--allow-secrets']), throwsArgumentError);
    expect(
      () => ServerOptions.parse(['--dart-define-from-file', 'k.json']),
      throwsArgumentError,
    );
  });

  test('phone editing is off unless asked for, and only for bytecode', () {
    final off = ServerOptions.parse([
      '--runtime',
      'bytecode',
      '--host-sdk',
      '/h',
    ]);
    expect(off.allowPhoneEdit, isFalse);
    final on = ServerOptions.parse([
      '--runtime',
      'bytecode',
      '--host-sdk',
      '/h',
      '--allow-phone-edit',
    ]);
    expect(on.allowPhoneEdit, isTrue);
    expect(
      () => ServerOptions.parse(['--allow-phone-edit']),
      throwsArgumentError,
    );
  });

  test('a define option still needs its value', () {
    expect(
      () => ServerOptions.parse([
        '--runtime',
        'bytecode',
        '--host-sdk',
        '/h',
        '--dart-define',
      ]),
      throwsArgumentError,
    );
  });
}
