import 'dart:convert';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'source_graph.dart';
import 'source_unit.dart';

typedef _Object = Map<String, dynamic>;

final class CompatibilityCatalog {
  CompatibilityCatalog(String bindings) {
    final json = jsonDecode(bindings) as _Object;
    for (final value in json['classes'] as List<dynamic>) {
      final declaration = value as _Object;
      final type =
          ((declaration['type'] as _Object)['type'] as _Object)['unresolved']
              as _Object;
      if (!(type['library'] as String).startsWith('package:flutter/')) continue;
      final constructors = declaration['constructors'] as _Object;
      _constructors[type['name'] as String] = constructors.map((name, value) {
        final function = ((value as _Object)['functionDescriptor'] as _Object);
        return MapEntry(
          name,
          (function['namedParams'] as List<dynamic>)
              .map((parameter) => (parameter as _Object)['name'] as String)
              .toSet(),
        );
      });
    }
  }
  final _constructors = <String, Map<String, Set<String>>>{};
  void check(SourceGraph graph, {Set<String> assets = const {}}) {
    final owned = graph.units.values.expand((unit) => unit.names).toSet();
    for (final unit in graph.units.values) {
      unit.result.unit.accept(_Calls(this, unit, owned, assets));
    }
  }
}

final class _Calls extends RecursiveAstVisitor<void> {
  _Calls(this.catalog, this.unit, this.owned, this.assets);
  final CompatibilityCatalog catalog;
  final SourceUnit unit;
  final Set<String> owned;
  final Set<String> assets;
  void check(
    String type,
    String constructor,
    ArgumentList arguments,
    int offset,
  ) {
    if (owned.contains(type)) return;
    final constructors = catalog._constructors[type];
    if (constructors == null) return;
    if (type == 'Image' && constructor != 'asset') {
      unit.fail(
        offset,
        'Use Image.asset() with a declared PNG. Other image sources are not enabled yet.',
      );
    }
    if (type == 'Image' &&
        constructor == 'asset' &&
        arguments.arguments.isNotEmpty) {
      final argument = arguments.arguments.first;
      if (argument is StringLiteral &&
          argument.stringValue != null &&
          !assets.contains(argument.stringValue)) {
        unit.fail(
          argument.offset,
          'Declare "${argument.stringValue}" under flutter.assets in pubspec.yaml.',
        );
      }
    }
    final allowed = constructors[constructor];
    if (allowed == null) return;
    for (final argument in arguments.arguments.whereType<NamedExpression>()) {
      final name = argument.name.label.name;
      if (!allowed.contains(name))
        unit.fail(
          argument.offset,
          '$type${constructor.isEmpty ? '' : '.$constructor'} does not support "$name" in this runner yet.',
        );
    }
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final type = node.constructorName.type;
    final prefix = type.importPrefix?.toSource().replaceAll('.', '');
    if (prefix == null || unit.flutterPrefixes.contains(prefix)) {
      check(
        type.name.lexeme,
        node.constructorName.name?.name ?? '',
        node.argumentList,
        node.offset,
      );
    }
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final target = node.target;
    if (target == null) {
      check(node.methodName.name, '', node.argumentList, node.offset);
    } else if (target is SimpleIdentifier) {
      if (unit.flutterPrefixes.contains(target.name)) {
        check(node.methodName.name, '', node.argumentList, node.offset);
      } else {
        check(
          target.name,
          node.methodName.name,
          node.argumentList,
          node.offset,
        );
      }
    } else if (target is PrefixedIdentifier &&
        unit.flutterPrefixes.contains(target.prefix.name)) {
      check(
        target.identifier.name,
        node.methodName.name,
        node.argumentList,
        node.offset,
      );
    }
    super.visitMethodInvocation(node);
  }
}
