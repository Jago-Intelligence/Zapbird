/// The Flutter the runner is built with, and the Dart language version that
/// comes with it. A project is compiled as the language version its pubspec asks
/// for, and the runner's compiler stops at this one.
const runnerFlutterVersion = '3.41.7';
const runnerDartLanguage = '3.11';

/// What [fixDartConstraint] found and did.
final class DartConstraintFix {
  const DartConstraintFix({this.text, this.from, this.to});

  /// The pubspec with the constraint lowered, or null when nothing was too new.
  final String? text;

  /// The constraint as written, such as `^3.13.0`.
  final String? from;

  /// What it was set to.
  final String? to;

  bool get changed => text != null;
}

final _sdkLine = RegExp(
  r'''^([ \t]+)sdk:[ \t]*(["']?)([^"'\r\n#]*?)\2[ \t]*(#[^\r\n]*)?(?=\r?$)''',
  multiLine: true,
);

/// The lowest Dart version [pubspec] says it needs, such as `3.13` for
/// `sdk: ^3.13.0`, or null when it names none.
String? dartLowerBound(String pubspec) {
  final line = _environmentSdk(pubspec);
  if (line == null) return null;
  final match = RegExp(r'(?:\^|>=)\s*(\d+)\.(\d+)').firstMatch(line.group(3)!);
  return match == null ? null : '${match.group(1)}.${match.group(2)}';
}

/// Whether the lowest Dart [pubspec] asks for is newer than the runner's.
bool dartTooNew(String pubspec) {
  final bound = dartLowerBound(pubspec);
  if (bound == null) return false;
  final parts = bound.split('.').map(int.parse).toList();
  final runner = runnerDartLanguage.split('.').map(int.parse).toList();
  return parts[0] > runner[0] ||
      (parts[0] == runner[0] && parts[1] > runner[1]);
}

/// The `sdk:` line inside the `environment:` block, not another `sdk:` such as
/// the one under `flutter:` in the dependencies.
RegExpMatch? _environmentSdk(String pubspec) {
  final block = RegExp(
    r'^environment:[ \t]*\r?\n((?:[ \t]+[^\r\n]*\r?\n?|[ \t]*\r?\n)*)',
    multiLine: true,
  ).firstMatch(pubspec);
  if (block == null) return null;
  final from = block.end - block.group(1)!.length;
  for (final match in _sdkLine.allMatches(pubspec)) {
    if (match.start >= from && match.end <= block.end) return match;
  }
  return null;
}

/// Lowers a Dart constraint that is newer than the runner's to the runner's, and
/// leaves everything else in [pubspec] as it was.
DartConstraintFix fixDartConstraint(String pubspec) {
  if (!dartTooNew(pubspec)) return const DartConstraintFix();
  final line = _environmentSdk(pubspec)!;
  final to = '^$runnerDartLanguage.0';
  final quote = line.group(2)!;
  final comment = line.group(4);
  final fixed =
      '${line.group(1)}sdk: $quote$to$quote${comment == null ? '' : ' $comment'}';
  return DartConstraintFix(
    text: pubspec.replaceRange(line.start, line.end, fixed),
    from: line.group(3)!.trim(),
    to: to,
  );
}
