import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'project_issue.dart';

final class SourceUnit {
  SourceUnit(this.path, String source, {String? location})
    : location = location ?? 'lib/$path',
      result = parseString(content: source, throwIfDiagnostics: false) {
    if (result.errors.isNotEmpty) {
      final error = result.errors.first;
      fail(error.offset, error.message);
    }
  }
  final String path;
  final String location;
  final ParseStringResult result;
  Never fail(int offset, String message) {
    final position = result.lineInfo.getLocation(offset);
    throw ProjectIssue(
      '$location:${position.lineNumber}:${position.columnNumber}: $message',
    );
  }

  Set<String> get names => result.unit.declarations
      .whereType<NamedCompilationUnitMember>()
      .map((declaration) => declaration.name.lexeme)
      .toSet();
  Iterable<String> imports() sync* {
    for (final directive in result.unit.directives) {
      if (directive is PartDirective || directive is PartOfDirective) {
        fail(
          directive.offset,
          'Part files are not supported yet. Use imports instead.',
        );
      }
      if (directive is ImportDirective && directive.deferredKeyword != null) {
        fail(directive.offset, 'Deferred imports are not supported yet.');
      }
      if (directive is NamespaceDirective &&
          directive.configurations.isNotEmpty) {
        fail(
          directive.offset,
          'Conditional imports and exports are not supported yet.',
        );
      }
      if (directive is UriBasedDirective) {
        final uri = directive.uri.stringValue;
        if (uri == null) fail(directive.offset, 'Use a plain import path.');
        yield uri;
      }
    }
  }

  Set<String> get flutterPrefixes => result.unit.directives
      .whereType<ImportDirective>()
      .where(
        (directive) =>
            directive.uri.stringValue?.startsWith('package:flutter/') == true,
      )
      .map((directive) => directive.prefix?.name)
      .whereType<String>()
      .toSet();
  void checkEntrypoint(String name) {
    final functions = result.unit.declarations
        .whereType<FunctionDeclaration>()
        .where((declaration) => declaration.name.lexeme == name)
        .toList();
    if (functions.length != 1) fail(0, 'Add a top-level $name() function.');
    final function = functions.single;
    if (function.functionExpression.body.isAsynchronous ||
        function.functionExpression.body.isGenerator) {
      fail(function.offset, '$name() must be synchronous in this runner.');
    }
    if (function.functionExpression.parameters?.parameters.isNotEmpty == true) {
      fail(function.offset, '$name() cannot take arguments in this runner.');
    }
  }
}
