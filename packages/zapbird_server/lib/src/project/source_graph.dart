import 'dart:convert';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'project_file.dart';
import 'project_issue.dart';
import 'resolved_packages.dart';
import 'source_unit.dart';

final class SourceGraph {
  SourceGraph(this.packages, this.units, this.entrypoint, this.package);
  final Map<String, Map<String, String>> packages;
  final Map<String, SourceUnit> units;
  final String entrypoint;
  final String package;
  Map<String, String> get sources => packages[package]!;
  Map<String, Map<String, String>> get dependencies => {
    for (final entry in packages.entries)
      if (entry.key != package) entry.key: entry.value,
  };

  static Future<SourceGraph> read(
    String root,
    String package,
    String entrypoint,
    String function,
  ) async {
    final resolver = await ResolvedPackages.open(root, package);
    final packages = <String, Map<String, String>>{};
    final units = <String, SourceUnit>{};
    final main = entrypoint.substring(4);
    final pending = [(resolver.project, main)];
    var size = 0;
    while (pending.isNotEmpty) {
      final (owner, path) = pending.removeLast();
      final uri = 'package:${owner.name}/$path';
      if (units.containsKey(uri)) continue;
      if (units.length >= ProjectLimits.files ||
          !safeProjectPath(path) ||
          !path.endsWith('.dart')) {
        throw const ProjectIssue(
          'Use at most 64 reachable Dart files inside package lib/ directories.',
        );
      }
      final bytes = await readProjectFile(
        owner.root,
        'lib/$path',
        ProjectLimits.fileBytes,
      );
      size += bytes.length;
      if (size > ProjectLimits.sourceBytes)
        throw const ProjectIssue('The Dart source exceeds 512 KiB.');
      final text = utf8.decode(bytes);
      final unit = SourceUnit(
        path,
        text,
        location: owner.name == package ? 'lib/$path' : uri,
      );
      (packages[owner.name] ??= {})[path] = text;
      units[uri] = unit;
      for (final reference in unit.imports()) {
        final target = Uri.tryParse(reference);
        if (target == null ||
            target.hasQuery ||
            target.hasFragment ||
            reference.contains('%') ||
            reference.contains('\\')) {
          unit.fail(0, 'Invalid import $reference.');
        }
        if (target.scheme == 'dart') {
          if (target.path == 'ffi')
            unit.fail(
              0,
              'dart:ffi needs native code and a runner integration.',
            );
          continue;
        }
        if (target.scheme == 'package') {
          if (!target.path.contains('/'))
            unit.fail(0, 'Use a package name and a Dart file in the import.');
          final name = target.path.split('/').first;
          if (name == 'flutter') continue;
          final dependency = name == owner.name
              ? owner
              : await resolver.dependency(name, owner);
          pending.add((dependency, target.path.substring(name.length + 1)));
        } else if (target.scheme.isEmpty &&
            !target.hasAuthority &&
            !target.path.startsWith('/')) {
          final resolved = Uri.parse(uri).resolveUri(target);
          if (!resolved.path.startsWith('${owner.name}/'))
            unit.fail(0, 'Imports must stay inside package lib/ directories.');
          pending.add((owner, resolved.path.substring(owner.name.length + 1)));
        } else {
          unit.fail(0, 'Imports must stay inside resolved packages.');
        }
      }
    }
    units['package:$package/$main']!.checkEntrypoint(function);
    return SourceGraph(
      Map.unmodifiable(
        packages.map(
          (name, files) =>
              MapEntry(name, Map<String, String>.unmodifiable(files)),
        ),
      ),
      Map.unmodifiable(units),
      main,
      package,
    );
  }
}
