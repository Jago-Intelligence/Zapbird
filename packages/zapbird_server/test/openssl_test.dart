import 'package:test/test.dart';
import 'package:zapbird_server/src/openssl.dart';

void main() {
  test('other systems use the openssl on the path', () {
    expect(opensslCommand(environment: {}, windows: false), 'openssl');
  });

  test('ZAPBIRD_OPENSSL wins', () {
    expect(
      opensslCommand(
        environment: {'ZAPBIRD_OPENSSL': r'D:\tools\openssl.exe'},
        windows: true,
      ),
      r'D:\tools\openssl.exe',
    );
  });

  test('Windows finds the openssl that Git for Windows brings', () {
    const git = r'C:\Program Files\Git\mingw64\bin\openssl.exe';
    expect(
      opensslCommand(
        environment: {'ProgramFiles': r'C:\Program Files'},
        exists: (path) => path == git,
        windows: true,
      ),
      git,
    );
  });

  test('Windows falls back to the path when nothing is installed', () {
    expect(
      opensslCommand(
        environment: {'ProgramFiles': r'C:\Program Files'},
        exists: (_) => false,
        windows: true,
      ),
      'openssl',
    );
  });
}
