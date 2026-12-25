/// Plain-language help for the compiler's errors about what a project may use.
///
/// The compiler checks a project against the runner's list of what it may call.
/// Its messages name Dart classes, which says little to someone who only added a
/// package. This says what the message means and what to try.
String? hintFor(String errorLine) {
  final text = errorLine;
  if (text.contains('Dynamic calls are not allowed')) {
    return 'A value with no type is being called. Give it a type, or cast it '
        '(for example `(value as Map).length`). When the file is inside a '
        'package, that package does it and is not supported in this runner.';
  }
  final kind = RegExp(
    r"Cannot (?:invoke (?:constructor|member)|use (?:class|extension type)|extend, implement or mix-in class|override member) '([^']+)'",
  ).firstMatch(text);
  if (kind == null) return null;
  final name = kind.group(1)!;
  final package = packageOf(name) ?? packageOf(text);
  final owner = package == null ? '' : ' It comes from the package $package.';
  if (text.contains('Cannot extend, implement or mix-in')) {
    return "'$name' can only be used as it is here: the runner allows extending "
        'the common Flutter classes (StatelessWidget, State, ChangeNotifier, '
        'and similar). Use composition instead of extending it.$owner';
  }
  if (text.contains('Cannot override member')) {
    return "Overriding '$name' is not supported in the runner. Use a public "
        'member of the class instead.$owner';
  }
  return "'$name' is not available in this runner.$owner If it is a package "
      'from pub.dev, check docs/compatibility/runner-packages.md for the '
      'packages this runner includes, and for how to use one that is missing.';
}

/// The package a Dart library address names, when it names one.
String? packageOf(String text) {
  final match = RegExp(r'package:([a-z0-9_]+)/').firstMatch(text);
  if (match != null) return match.group(1);
  final cache = RegExp(
    r'/(?:hosted/[^/]+|git)/([a-z0-9_]+)-[0-9][^/]*/',
  ).firstMatch(text);
  return cache?.group(1);
}

/// The packages the errors point at, to open the report with.
List<String> packagesIn(Iterable<String> errors) =>
    {for (final error in errors) ?packageOf(error)}.toList()..sort();
