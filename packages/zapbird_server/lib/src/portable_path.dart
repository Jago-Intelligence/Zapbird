import 'dart:io';

/// [path] with `/` between its parts, on every system.
///
/// Windows lists files with `\`, while URIs, archive entries and the paths this
/// code builds itself use `/`. Paths are compared in this one form, so a file is
/// found the same way everywhere. Windows accepts `/` when a path is opened.
String portablePath(String path, {bool? windows}) =>
    (windows ?? Platform.isWindows) ? path.replaceAll(r'\', '/') : path;

/// Whether [path] is absolute on this system: `/x`, and on Windows also `C:\x`,
/// `C:/x` and `\\server\share`.
bool isAbsolutePath(String path, {bool? windows}) {
  if (path.startsWith('/')) return true;
  if (!(windows ?? Platform.isWindows)) return false;
  return RegExp(r'^[A-Za-z]:[\\/]').hasMatch(path) || path.startsWith(r'\\');
}

/// The last part of [path]: the file or folder name.
String baseName(String path) {
  final parts = portablePath(path).split('/');
  for (var i = parts.length - 1; i >= 0; i--) {
    if (parts[i].isNotEmpty) return parts[i];
  }
  return '';
}

/// [path] relative to [root], with `/` between its parts, or null when it is
/// not inside [root]. On Windows the drive letter's case does not matter.
String? relativeTo(String path, String root, {bool? windows}) {
  final isWindows = windows ?? Platform.isWindows;
  var full = portablePath(path, windows: isWindows);
  var base = portablePath(root, windows: isWindows);
  if (base.endsWith('/')) base = base.substring(0, base.length - 1);
  if (isWindows) {
    final lower = full.toLowerCase();
    final lowerBase = base.toLowerCase();
    if (!lower.startsWith('$lowerBase/')) return null;
    return full.substring(base.length + 1);
  }
  if (!full.startsWith('$base/')) return null;
  full = full.substring(base.length + 1);
  return full;
}

/// The executables to look for when running [name] on this system: the name
/// itself, and on Windows the forms with `.exe`, `.bat` and `.cmd`.
List<String> executableNames(String name, {bool? windows}) {
  final isWindows = windows ?? Platform.isWindows;
  if (!isWindows ||
      RegExp(r'\.(exe|bat|cmd)$', caseSensitive: false).hasMatch(name)) {
    return [name];
  }
  return ['$name.exe', '$name.bat', '$name.cmd', name];
}

/// The file [name] runs, from PATH, or null when there is none.
String? findOnPath(String name, {Map<String, String>? environment}) {
  final env = environment ?? Platform.environment;
  final path = env['PATH'] ?? env['Path'] ?? '';
  for (final folder in path.split(Platform.isWindows ? ';' : ':')) {
    if (folder.isEmpty) continue;
    for (final candidate in executableNames(name)) {
      final file = File('$folder${Platform.pathSeparator}$candidate');
      if (file.existsSync()) return file.path;
    }
  }
  return null;
}

/// Windows runs `.bat` and `.cmd` files only through its command shell.
bool needsShell(String executable) =>
    Platform.isWindows &&
    RegExp(r'\.(bat|cmd)$', caseSensitive: false).hasMatch(executable);

/// How to start [name]: the file to run and whether it needs the command shell.
/// On Windows a bare name such as `flutter` is found on PATH as `flutter.bat`,
/// which Windows starts only through its shell. Elsewhere it runs as it is.
({String executable, bool shell}) resolveExecutable(String name) {
  if (!Platform.isWindows) return (executable: name, shell: false);
  final path = name.contains('/') || name.contains(r'\')
      ? name
      : findOnPath(name) ?? name;
  return (executable: path, shell: needsShell(path));
}
