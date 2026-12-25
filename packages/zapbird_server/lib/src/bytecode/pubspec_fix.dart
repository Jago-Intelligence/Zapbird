/// What [pinPackages] did to a pubspec.
final class PubspecFix {
  const PubspecFix(this.text, this.changes, this.manual);

  /// The new pubspec text.
  final String text;

  /// One line for each edit that was made.
  final List<String> changes;

  /// Packages that could not be edited safely, with what to do by hand.
  final List<String> manual;

  bool get changed => changes.isNotEmpty;
}

final _section = RegExp(r'^([A-Za-z_][A-Za-z0-9_]*):\s*(#.*)?$');

/// Sets each package in [versions] to exactly that version.
///
/// A package the project asks for directly gets its constraint replaced. One
/// that only another package asks for goes in `dependency_overrides`. Anything
/// else in the file is left as it was, including comments.
PubspecFix pinPackages(String pubspec, Map<String, String> versions) {
  final crlf = pubspec.contains('\r\n');
  final lines = pubspec.split(RegExp(r'\r?\n'));
  final changes = <String>[];
  final manual = <String>[];
  final workspace = RegExp(
    r'^resolution:\s*workspace\s*(#.*)?$',
    multiLine: true,
  ).hasMatch(pubspec);

  int? sectionStart(String name) {
    for (var i = 0; i < lines.length; i++) {
      final match = _section.firstMatch(lines[i]);
      if (match != null && match.group(1) == name) return i;
    }
    return null;
  }

  int sectionEnd(int start) {
    var end = start + 1;
    while (end < lines.length &&
        (lines[end].trim().isEmpty ||
            lines[end].startsWith(' ') ||
            lines[end].startsWith('\t'))) {
      end++;
    }
    while (end > start + 1 && lines[end - 1].trim().isEmpty) {
      end--;
    }
    return end;
  }

  /// The line of [name] in [section] and the form it is written in.
  ({int line, String? value})? find(String section, String name) {
    final start = sectionStart(section);
    if (start == null) return null;
    final end = sectionEnd(start);
    final pattern = RegExp(
      '^  ${RegExp.escape(name)}:\\s*([^#]*?)\\s*(#.*)?\$',
    );
    for (var i = start + 1; i < end; i++) {
      final match = pattern.firstMatch(lines[i]);
      if (match != null) {
        final value = match.group(1)!;
        return (line: i, value: value.isEmpty ? null : value);
      }
    }
    return null;
  }

  for (final entry in versions.entries) {
    final name = entry.key;
    final version = entry.value;
    final override = find('dependency_overrides', name);
    final direct = find('dependencies', name) ?? find('dev_dependencies', name);
    final target = override ?? direct;
    if (target != null) {
      if (target.value == null) {
        manual.add(
          '$name is written as a map (path, git or hosted). Set it to $version by hand.',
        );
        continue;
      }
      final current = target.value!.replaceAll(RegExp('^["\']|["\']\$'), '');
      if (current == version) continue;
      final line = lines[target.line];
      lines[target.line] = line.replaceFirstMapped(
        RegExp('^(  ${RegExp.escape(name)}:\\s*)[^#]*?(\\s*(#.*)?)\$'),
        (m) => '${m[1]}$version${m[2]}',
      );
      changes.add('$name: $current -> $version');
      continue;
    }
    if (workspace) {
      manual.add(
        '$name is not listed in this package, which belongs to a workspace. '
        'Add "$name: $version" under dependency_overrides in the workspace root pubspec.yaml.',
      );
      continue;
    }
    final start = sectionStart('dependency_overrides');
    if (start != null) {
      lines.insert(sectionEnd(start), '  $name: $version');
    } else {
      while (lines.isNotEmpty && lines.last.trim().isEmpty) {
        lines.removeLast();
      }
      lines
        ..add('')
        ..add('dependency_overrides:')
        ..add('  $name: $version')
        ..add('');
    }
    changes.add('$name: added to dependency_overrides at $version');
  }
  return PubspecFix(lines.join(crlf ? '\r\n' : '\n'), changes, manual);
}
