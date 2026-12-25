import 'dart:convert';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

void main() {
  final png = Uint8List.fromList([
    0x89,
    0x50,
    0x4E,
    0x47,
    0x0D,
    0x0A,
    0x1A,
    0x0A,
  ]);

  test('an app name, its ids and icon survive the message', () {
    final info = AppInfo(
      name: 'My App',
      bundleId: 'com.example.myapp',
      androidId: 'com.example.myapp',
      icon: png,
    );
    final back = AppInfo.decode(utf8.encode(jsonEncode(info.toJson())));
    expect(back.name, 'My App');
    expect(back.bundleId, 'com.example.myapp');
    expect(back.androidId, 'com.example.myapp');
    expect(back.icon, png);
  });

  test('only the name is needed', () {
    final back = AppInfo.decode(
      utf8.encode(jsonEncode({'schemaVersion': 1, 'name': 'Demo'})),
    );
    expect(back.bundleId, isNull);
    expect(back.icon, isNull);
  });

  test('a message that is not what it says is refused', () {
    for (final bad in [
      {'schemaVersion': 1, 'name': ''},
      {'schemaVersion': 2, 'name': 'x'},
      {'schemaVersion': 1, 'name': 'x', 'other': 1},
      {'schemaVersion': 1, 'name': 'x', 'bundleId': 'has space'},
      {
        'schemaVersion': 1,
        'name': 'x',
        'icon': base64Encode([1, 2, 3, 4, 5, 6, 7, 8, 9]),
      },
      {'schemaVersion': 1, 'name': 'x', 'icon': 'not base64!'},
    ]) {
      expect(
        () => AppInfo.fromJson(bad),
        throwsA(isA<ContractException>()),
        reason: '$bad',
      );
    }
  });
}
