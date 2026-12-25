import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

/// The digest that names a bundle: a hash over every path, digest and size in
/// path order. Server and runner both compute it, so a manifest cannot claim a
/// digest that its file list does not produce.
String kernelBundleDigest(Iterable<BundleFile> files) {
  final sorted = files.toList()..sort((a, b) => a.path.compareTo(b.path));
  final lines = StringBuffer();
  for (final file in sorted) {
    lines.write('${file.path}\x00${file.digest}\x00${file.size}\n');
  }
  return sha256.convert(utf8.encode(lines.toString())).toString();
}

/// Whether [manifest]'s digest matches its files.
bool kernelBundleDigestMatches(KernelBundleManifest manifest) =>
    kernelBundleDigest(manifest.files) == manifest.digest;
