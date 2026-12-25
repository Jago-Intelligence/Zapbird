import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_server/zapbird_server.dart';

void main() {
  group('on Windows', () {
    test('paths are compared with forward slashes', () {
      expect(
        portablePath(r'C:\Users\me\app\lib\main.dart', windows: true),
        'C:/Users/me/app/lib/main.dart',
      );
      expect(portablePath('/Users/me/app', windows: false), '/Users/me/app');
    });

    test(
      'a path inside the project is relative to it, whatever the slashes',
      () {
        expect(
          relativeTo(
            r'C:\Users\me\app\lib\main.dart',
            r'C:\Users\me\app',
            windows: true,
          ),
          'lib/main.dart',
        );
        expect(
          relativeTo(
            'C:/Users/me/app/lib/a.dart',
            r'C:\Users\me\app\',
            windows: true,
          ),
          'lib/a.dart',
        );
        // Windows paths do not care about case.
        expect(
          relativeTo(
            r'c:\users\ME\app\lib\a.dart',
            r'C:\Users\me\app',
            windows: true,
          ),
          'lib/a.dart',
        );
      },
    );

    test('a path outside the project is not relative to it', () {
      expect(
        relativeTo(
          r'C:\Users\me\application\x.dart',
          r'C:\Users\me\app',
          windows: true,
        ),
        isNull,
      );
      expect(
        relativeTo(r'D:\app\lib\a.dart', r'C:\app', windows: true),
        isNull,
      );
    });

    test('flutter is looked for as flutter.exe, .bat or .cmd', () {
      expect(executableNames('flutter', windows: true), [
        'flutter.exe',
        'flutter.bat',
        'flutter.cmd',
        'flutter',
      ]);
      expect(executableNames('code.cmd', windows: true), ['code.cmd']);
      expect(executableNames('flutter', windows: false), ['flutter']);
    });
  });

  test('the base name is the last part of a path', () {
    expect(baseName('/a/b/.env'), '.env');
    expect(baseName('/a/b/'), 'b');
  });

  test('on this system a project file is relative to its project', () {
    final root = Directory.systemTemp.path;
    expect(
      relativeTo(
        '$root${Platform.pathSeparator}x${Platform.pathSeparator}y.dart',
        root,
      ),
      'x/y.dart',
    );
  });
}
