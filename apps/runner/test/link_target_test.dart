import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/connection/link_target.dart';

void main() {
  group('parse', () {
    test('an address with a port, as typed in Expo Go', () {
      expect(
        LinkTarget.parse('192.168.0.65:8443').toString(),
        'https://192.168.0.65:8443',
      );
    });

    test('the port defaults to the server default', () {
      expect(
        LinkTarget.parse('192.168.0.65').toString(),
        'https://192.168.0.65:8443',
      );
    });

    test('the scheme is ignored, and so is a path', () {
      expect(
        LinkTarget.parse('http://192.168.0.153:3000').toString(),
        'https://192.168.0.153:3000',
      );
      expect(
        LinkTarget.parse(
          'https://192.168.0.153:3000/some/path?x=1#y',
        ).toString(),
        'https://192.168.0.153:3000',
      );
      expect(
        LinkTarget.parse('  HTTP://10.0.0.7:9000  ').toString(),
        'https://10.0.0.7:9000',
      );
    });

    test('only private network addresses are accepted', () {
      for (final bad in [
        '8.8.8.8:8443',
        'https://1.1.1.1',
        '203.0.113.5:9000',
        'localhost:8443',
        'example.com',
        '192.168.0.65.1',
        '192.168.0',
        '999.1.1.1',
      ]) {
        expect(LinkTarget.parse(bad), isNull, reason: bad);
      }
    });

    test('a port outside the server range is refused', () {
      for (final bad in [
        '192.168.0.65:80',
        '192.168.0.65:70000',
        '192.168.0.65:abc',
        '192.168.0.65:',
      ]) {
        expect(LinkTarget.parse(bad), isNull, reason: bad);
      }
    });

    test('other schemes and stray text are refused', () {
      for (final bad in [
        'ftp://192.168.0.65:8443',
        'exp://192.168.0.65:8081',
        '',
        '   ',
        'hello world',
        '192.168.0.65:8443:1',
      ]) {
        expect(LinkTarget.parse(bad), isNull, reason: bad);
      }
    });
  });

  group('looksLikeAddress', () {
    test('addresses and urls are addresses', () {
      for (final yes in [
        '192.168.0.65',
        '192.168.0.65:8443',
        'http://192.168.0.153:3000',
        'https://host.local:1',
        '10.0.0.1/path',
      ]) {
        expect(LinkTarget.looksLikeAddress(yes), isTrue, reason: yes);
      }
    });

    test('tickets and links are not', () {
      for (final no in [
        '{"schemaVersion":1}',
        'zapbird://pair?ticket=abc',
        'zapbird:something',
        '',
        'just words',
      ]) {
        expect(LinkTarget.looksLikeAddress(no), isFalse, reason: no);
      }
    });
  });
}
