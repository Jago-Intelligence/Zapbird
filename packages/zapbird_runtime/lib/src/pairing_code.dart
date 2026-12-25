import 'dart:convert';
import 'package:crypto/crypto.dart';

/// A short code that both ends work out from the certificate the phone saw and a
/// number the phone chose. When the phone connects without a QR code, the person
/// compares the code on the phone with the one on the computer. If someone sits
/// between them with a certificate of their own, the phone sees another
/// certificate and the codes differ.
String pairingCode(List<int> certificate, String nonce) {
  final digest = sha256.convert([...certificate, ...utf8.encode(nonce)]).bytes;
  final number =
      (digest[0] << 24 | digest[1] << 16 | digest[2] << 8 | digest[3]) %
      1000000;
  return number.toString().padLeft(6, '0');
}

/// The code as it is shown: `482 913`.
String showPairingCode(String code) =>
    '${code.substring(0, 3)} ${code.substring(3)}';
