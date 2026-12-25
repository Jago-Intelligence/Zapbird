import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

void main() {
  Uint8List png() => File('test/fixtures/blue.png').readAsBytesSync();
  test('bundle round trips without sharing mutable input', () {
    final bytes = png();
    final bundle = ApplicationBundle(Uint8List.fromList([1, 2]), {
      'assets/pixel.png': bytes,
    });
    bytes[0] = 0;
    final copy = ApplicationBundle.decode(bundle.encode());
    expect(copy.bytecode, [1, 2]);
    expect(copy.assets['assets/pixel.png'], png());
    expect(
      () => copy.assets['assets/pixel.png']![0] = 0,
      throwsUnsupportedError,
    );
    expect(() => copy.assets.clear(), throwsUnsupportedError);
  });
  test('asset paths cannot escape or name a remote resource', () {
    for (final path in [
      '../x.png',
      '/x.png',
      'https://host/x.png',
      r'assets\x.png',
      'assets/%2e.png',
      'assets/x.jpg',
    ]) {
      expect(
        () => ApplicationBundle(Uint8List.fromList([1]), {path: png()}),
        throwsFormatException,
      );
    }
  });
  test('bundle fields and asset count are bounded', () {
    expect(
      () => ApplicationBundle.decode(
        Uint8List.fromList(
          utf8.encode(
            jsonEncode({
              'version': 1,
              'bytecode': 'AQ==',
              'assets': <String, String>{},
              'extra': true,
            }),
          ),
        ),
      ),
      throwsFormatException,
    );
    expect(
      () => ApplicationBundle(Uint8List.fromList([1]), {
        for (var i = 0; i < 33; i++) 'assets/$i.png': png(),
      }),
      throwsFormatException,
    );
  });
  test('PNG dimensions and complete chunks are checked before decoding', () {
    final oversized = png();
    ByteData.sublistView(oversized).setUint32(16, 99999);
    expect(() => pngPixelCount(oversized), throwsFormatException);
    expect(
      () => pngPixelCount(Uint8List.fromList(png().take(32).toList())),
      throwsFormatException,
    );
    expect(pngPixelCount(png()), 1);
  });
}
