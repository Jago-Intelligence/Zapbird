import 'dart:convert';
import 'dart:io';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';

Future<void> main(List<String> arguments) async {
  final root = File.fromUri(Platform.script).parent.parent.parent;
  final config = File('${root.path}/.dart_tool/package_config.json');
  final packages =
      jsonDecode(await config.readAsString()) as Map<String, dynamic>;
  final flutter = (packages['packages'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .singleWhere((package) => package['name'] == 'flutter');
  final sdk = Directory.fromUri(
    config.uri.resolve(flutter['rootUri'] as String),
  );
  final bindings =
      jsonDecode(
            await File(
              '${root.path}/packages/zapbird_runtime/lib/src/application/bindings.json',
            ).readAsString(),
          )
          as Map<String, dynamic>;
  final bound = <String, Map<String, dynamic>>{};
  for (final value in bindings['classes'] as List<dynamic>) {
    final declaration = value as Map<String, dynamic>;
    final type =
        ((declaration['type'] as Map)['type'] as Map)['unresolved'] as Map;
    if ((type['library'] as String).startsWith('package:flutter/')) {
      bound[type['name'] as String] = declaration;
    }
  }
  final classes = <String, ClassDeclaration>{};
  final libraries = <String, String>{};
  final files = await Directory(
    '${sdk.path}/lib/src',
  ).list(recursive: true).toList();
  files.sort((a, b) => a.path.compareTo(b.path));
  for (final file in files) {
    if (file is! File || !file.path.endsWith('.dart')) continue;
    final unit = parseString(
      content: await file.readAsString(),
      throwIfDiagnostics: false,
    ).unit;
    for (final declaration in unit.declarations.whereType<ClassDeclaration>()) {
      classes[declaration.name.lexeme] = declaration;
      libraries[declaration.name.lexeme] =
          'package:flutter/${file.path.substring(sdk.path.length + 5)}';
    }
  }
  final widgets = {'Widget'};
  var changed = true;
  while (changed) {
    changed = false;
    for (final entry in classes.entries) {
      if (widgets.contains(entry.value.extendsClause?.superclass.name.lexeme) &&
          widgets.add(entry.key)) {
        changed = true;
      }
    }
  }
  final names = widgets.toList()..sort();
  final rows = <Map<String, Object?>>[];
  for (final name in names) {
    final declaration = classes[name];
    if (name.startsWith('_') ||
        declaration == null ||
        declaration.abstractKeyword != null)
      continue;
    final bridge = bound[name];
    final constructors = bridge?['constructors'] as Map<String, dynamic>? ?? {};
    final entries = <Map<String, Object?>>[];
    for (final constructor
        in declaration.members.whereType<ConstructorDeclaration>()) {
      final constructorName = constructor.name?.lexeme ?? '';
      if (constructorName.startsWith('_')) continue;
      final parameters = constructor.parameters.parameters
          .where((parameter) => parameter.isNamed)
          .map((parameter) => parameter.name?.lexeme)
          .whereType<String>()
          .toSet();
      final descriptor = constructors[constructorName] as Map<String, dynamic>?;
      final provided = descriptor == null
          ? <String>{}
          : (((descriptor['functionDescriptor'] as Map)['namedParams'])
                    as List<dynamic>)
                .map((parameter) => (parameter as Map)['name'] as String)
                .toSet();
      entries.add({
        'constructor': constructorName,
        'declared': descriptor != null,
        'namedParameters': parameters.toList()..sort(),
        'missingParameters': parameters.difference(provided).toList()..sort(),
        'extraParameters': provided.difference(parameters).toList()..sort(),
      });
    }
    if (entries.isEmpty) continue;
    rows.add({
      'class': name,
      'library': libraries[name],
      'bound': bridge != null,
      'constructors': entries,
    });
  }
  final report = {
    'scope':
        'Public concrete Widget subclasses found through superclass traversal, and named constructor arguments. Declarations do not prove runtime support. Methods, getters, callbacks, enum values and positional parameters are not audited here.',
    'flutter': '3.41.7',
    'widgets': rows,
  };
  final content = '${const JsonEncoder.withIndent('  ').convert(report)}\n';
  final target = File(
    '${root.path}/tooling/compatibility/widget-coverage.json',
  );
  if (arguments.contains('--check')) {
    if (!await target.exists() || await target.readAsString() != content) {
      throw StateError(
        'Widget coverage changed. Regenerate and review the report.',
      );
    }
  } else {
    await target.parent.create(recursive: true);
    await target.writeAsString(content);
  }
  final declared = rows.where((row) => row['bound'] == true).length;
  stdout.writeln(
    'Widget declarations: $declared of ${rows.length} audited concrete classes. Runtime coverage remains partial.',
  );
}
