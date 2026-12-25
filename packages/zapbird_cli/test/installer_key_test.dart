import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_server/zapbird_server.dart';

void main() {
  // The installers check the program against the publisher's key. It has to be
  // the same key that the program itself checks the SDK list with.
  for (final name in ['install.sh', 'install.ps1']) {
    test('$name holds the publisher key of the SDK list', () {
      final script = File('../../install/$name').readAsStringSync();
      expect(script, contains(sdkPublicKeyPem));
    });
  }

  test('the installers point at the published list address', () {
    final script = File('../../install/install.sh').readAsStringSync();
    expect(
      Uri.parse(defaultSdkIndexUrl).host,
      Uri.parse(RegExp(r'https://[^\s}]+').firstMatch(script)!.group(0)!).host,
    );
  });
}
