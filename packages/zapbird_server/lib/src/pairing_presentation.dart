import 'dart:convert';
import 'dart:io';

import 'package:qr/qr.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

final class PairingPresentation {
  PairingPresentation._(this.directory, this.terminalQr, this.terminalWidth);
  final Directory directory;
  final String terminalQr;
  final int terminalWidth;
  String get path => '${directory.path}/pairing.html';
  static Future<PairingPresentation> create(PairingTicket ticket) async {
    final directory = await Directory.systemTemp.createTemp('zapbird_pair_');
    try {
      if (!Platform.isWindows) {
        final result = await Process.run('chmod', ['700', directory.path]);
        if (result.exitCode != 0)
          throw StateError('Cannot protect pairing directory');
      }
      final code = QrImage(
        QrCode.fromData(
          data: jsonEncode(ticket.toJson()),
          errorCorrectLevel: QrErrorCorrectLevel.M,
        ),
      );
      final side = code.moduleCount + 8;
      final svg = StringBuffer(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 $side $side"><rect width="$side" height="$side" fill="white"/><g fill="black">',
      );
      for (var row = 0; row < code.moduleCount; row++) {
        for (var col = 0; col < code.moduleCount; col++) {
          if (code.isDark(row, col))
            svg.write(
              '<rect x="${col + 4}" y="${row + 4}" width="1" height="1"/>',
            );
        }
      }
      svg.write('</g></svg>');
      await File('${directory.path}/pairing.svg').writeAsString(svg.toString());
      final html =
          '<!doctype html><title>Zapbird pairing</title>'
          """<meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src file:; style-src 'unsafe-inline'">"""
          '<body style="text-align:center;font:20px system-ui"><h1>Open ${ticket.project}</h1>'
          '<p>Scan inside Zapbird. Keep this QR private.</p><img src="pairing.svg" width="600" height="600">'
          '<p>Pairing expires after five minutes. Native capabilities: none.</p></body>';
      await File('${directory.path}/pairing.html').writeAsString(html);
      final terminal = StringBuffer();
      bool dark(int row, int col) =>
          row >= 4 &&
          col >= 4 &&
          row < side - 4 &&
          col < side - 4 &&
          code.isDark(row - 4, col - 4);
      for (var row = 0; row < side; row += 2) {
        terminal.write('\x1b[30;47m');
        for (var col = 0; col < side; col++) {
          terminal.write(
            dark(row, col)
                ? (dark(row + 1, col) ? '█' : '▀')
                : (dark(row + 1, col) ? '▄' : ' '),
          );
        }
        terminal.writeln('\x1b[0m');
      }
      return PairingPresentation._(directory, terminal.toString(), side);
    } catch (_) {
      await directory.delete(recursive: true);
      rethrow;
    }
  }

  Future<void> close() => directory.delete(recursive: true);
}
