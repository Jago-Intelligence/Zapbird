import 'dart:convert';
import 'dart:io';

import 'package:yaml/yaml.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

import '../kernel/project_files.dart';
import '../server_options.dart';
import 'development_check.dart';

Future<String> checkProject(ServerOptions options) async {
  final root = options.project.absolute;
  if (!await root.exists())
    throw DevelopmentException(
      'Project folder not found: ${root.path}. Check --project for a spelling mistake.',
    );
  if (!options.kernel && !options.bytecode) {
    final config = File('${root.path}/app.json');
    if (!await config.exists())
      throw const DevelopmentException(
        'The interpreted runtimes need app.json. Use the default kernel runtime for a normal Flutter app.',
      );
    if (await config.length() > ProtocolLimits.maxManifestBytes)
      throw const DevelopmentException('app.json is too large.');
    final manifest = ProjectManifest.decode(await config.readAsBytes());
    if (!await File('${root.path}/${manifest.entrypoint}').exists())
      throw const DevelopmentException(
        'The app.json entrypoint is missing. Correct its path.',
      );
    return '${manifest.name} · ${root.path}';
  }
  final pubspec = File('${root.path}/pubspec.yaml');
  if (!await pubspec.exists())
    throw DevelopmentException(
      'No pubspec.yaml in ${root.path}. Pass --project with your Flutter app folder.',
    );
  if (await pubspec.length() > 1024 * 1024)
    throw const DevelopmentException('pubspec.yaml is too large.');
  final Object? yaml;
  try {
    yaml = loadYaml(await pubspec.readAsString());
  } on YamlException {
    throw const DevelopmentException(
      'pubspec.yaml is not valid YAML. Correct it before starting.',
    );
  }
  if (yaml is! YamlMap ||
      yaml['name'] is! String ||
      !RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(yaml['name'] as String)) {
    throw const DevelopmentException(
      'pubspec.yaml needs a valid Dart package name.',
    );
  }
  if ((options.kernel || options.bytecode) &&
      (yaml['dependencies'] is! YamlMap ||
          !(yaml['dependencies'] as YamlMap).containsKey('flutter'))) {
    throw const DevelopmentException(
      'This folder is not a Flutter app. Pass --project with the app folder, not the workspace root.',
    );
  }
  if (!await File('${root.path}/lib/main.dart').exists())
    throw const DevelopmentException(
      'lib/main.dart is missing. Pass --project with your app folder.',
    );
  final config = await findPackageConfig(root);
  if (config == null)
    throw DevelopmentException(
      'Dependencies are unresolved. Run flutter pub get in ${root.path}, then retry.',
    );
  try {
    if (await config.length() > 8 * 1024 * 1024)
      throw const FormatException('Package config is too large');
    final data = jsonDecode(await config.readAsString());
    if (data is! Map || data['configVersion'] != 2 || data['packages'] is! List)
      throw const FormatException('Invalid package config');
  } on FormatException {
    throw const DevelopmentException(
      'Package configuration is invalid. Run flutter pub get to recreate it.',
    );
  }
  return '${yaml['name']} · ${root.path}';
}
