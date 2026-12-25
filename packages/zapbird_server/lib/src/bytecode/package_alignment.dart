import 'bytecode_host.dart';

/// A package version in the project that the runner build cannot use.
final class PackageMismatch {
  const PackageMismatch(this.name, this.project, this.runner);
  final String name;
  final String project;
  final String runner;

  @override
  String toString() =>
      'This project uses $name $project, but this runner has $runner built in. '
      'Set $name to $runner in pubspec.yaml and run flutter pub get.';
}

final class AlignedPackages {
  const AlignedPackages(this.config, this.mismatches);

  /// A package configuration for the compiler.
  final Map<String, Object?> config;
  final List<PackageMismatch> mismatches;
}

/// The version of a hosted package, read from where it was unpacked
/// (`.../name-1.2.3/`), or null for anything else.
String? hostedVersion(String name, String rootUri) {
  final match = RegExp(
    '/${RegExp.escape(name)}-([0-9A-Za-z.+_-]+)/?\$',
  ).firstMatch(Uri.parse(rootUri).path);
  return match?.group(1);
}

/// Combines the project's package configuration with the runner's.
///
/// The project supplies its own code and its other dependencies, which are
/// compiled into the bytecode. Packages the runner already contains come from
/// the runner's own configuration, so the bytecode is built against exactly the
/// code that will run it. A bundled package at a different version in the
/// project is reported, since its bytecode would call something else.
AlignedPackages alignPackages({
  required Map<String, Object?> project,
  required Uri projectBase,
  required Map<String, Object?> runner,
  required BytecodeHost host,
}) {
  final result = <String, Map<String, Object?>>{};
  final mismatches = <PackageMismatch>[];
  for (final entry in _entries(project)) {
    final name = entry['name']! as String;
    final root = projectBase.resolve(entry['rootUri']! as String).toString();
    result[name] = {...entry, 'rootUri': root};
  }
  for (final entry in _entries(runner)) {
    final name = entry['name']! as String;
    if (!host.isShared(name)) continue;
    final bundled = host.bundled[name];
    final theirs = result[name];
    if (bundled != null && theirs != null) {
      final version = hostedVersion(name, theirs['rootUri']! as String);
      if (version != null && version != bundled) {
        mismatches.add(PackageMismatch(name, version, bundled));
      }
    }
    // A host moved to another folder names its packages from its own folder.
    result[name] = {
      ...entry,
      'rootUri': host.packages.uri
          .resolve(entry['rootUri']! as String)
          .toString(),
    };
  }
  return AlignedPackages({
    'configVersion': 2,
    'packages': result.values.toList(),
  }, mismatches);
}

Iterable<Map<String, Object?>> _entries(Map<String, Object?> config) sync* {
  final packages = config['packages'];
  if (packages is! List) {
    throw const FormatException('Package configuration has no packages');
  }
  for (final entry in packages) {
    if (entry is Map<String, Object?> &&
        entry['name'] is String &&
        entry['rootUri'] is String) {
      yield entry;
    }
  }
}
