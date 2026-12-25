import 'dart:convert';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:crypto/crypto.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

/// Decides whether a save can replace method bodies in code that is running.
///
/// Only bodies of ordinary methods, getters, setters and top-level functions may
/// change. Everything else a running object was built from has to stay exactly
/// as it was, compared token by token so comments and formatting do not count.
/// Anything else asks for a restart, and says where.
/// Marks a body that must restart whatever the runner supports.
const unsupportedShape = 'unsupported-shape';

abstract final class PatchAnalyzer {
  /// [before] and [after] map a library URI (`package:app/main.dart`) to its
  /// source. [supported] is what the runner can replace. [entry] is the name of
  /// the entry function, which never runs again on a patch.
  static PatchAnalysis analyze({
    required Map<String, String> before,
    required Map<String, String> after,
    required Set<String> supported,
    String entry = 'main',

    /// The patch compiler can give an existing field a new value.
    bool renewFields = false,
  }) {
    final causes = <RestartCause>[];
    for (final library in {...before.keys, ...after.keys}.toList()..sort()) {
      if (!before.containsKey(library) || !after.containsKey(library)) {
        causes.add(RestartCause(RestartReason.libraries, library));
      }
    }
    final members = <PatchMember>[];
    final added = <PatchAddition>[];
    final kept = <String>[];
    final renewals = <_Renewal>[];
    var changed = false;
    for (final library in before.keys.toList()..sort()) {
      final newer = after[library];
      if (newer == null) continue;
      final old = before[library]!;
      if (old == newer) continue;
      final oldUnit = _Unit.parse(library, old);
      final newUnit = _Unit.parse(library, newer);
      if (newUnit == null) return const PatchAnalysis.invalid();
      if (oldUnit == null) {
        causes.add(RestartCause(RestartReason.libraries, library));
        continue;
      }
      // A part belongs to a library it is compiled with, so an edit to either
      // side is not mapped to the library the loaded code came from.
      if (oldUnit.hasParts || newUnit.hasParts) {
        causes.add(RestartCause(RestartReason.libraries, '$library (part)'));
        continue;
      }
      // Imports may only be added: removing one can change what a name in
      // code that did not change refers to.
      if (!newUnit.directives.containsAll(oldUnit.directives)) {
        causes.add(RestartCause(RestartReason.libraries, '$library (imports)'));
        continue;
      }
      final addedClasses = <String>{};
      for (final name in newUnit.declarations.keys) {
        final next = newUnit.declarations[name]!;
        final previous = oldUnit.declarations[name];
        if (previous == null) {
          switch (next.kind) {
            case _Kind.plainClass:
              addedClasses.add(next.name);
              added.add(PatchAddition(library, '', next.name, 'add-class'));
            case _Kind.variable:
              for (final variable in next.variables) {
                added.add(PatchAddition(library, '', variable, 'add-variable'));
              }
            case _Kind.function:
              break; // A body; added below.
            case _Kind.other:
              causes.add(
                RestartCause(
                  RestartReason.declarations,
                  '$library ${next.name}',
                ),
              );
          }
          continue;
        }
        if (previous.kind != next.kind || previous.header != next.header) {
          causes.add(
            RestartCause(RestartReason.declarations, '$library ${next.name}'),
          );
          continue;
        }
        for (final key in next.plain.keys) {
          final was = previous.plain[key];
          final now = next.plain[key]!;
          if (was == now) continue;
          final field = next.fields[key];
          if (was == null && field != null && next.kind == _Kind.plainClass) {
            added.add(PatchAddition(library, next.name, field, 'add-field'));
            continue;
          }
          if (was == null && next.kind == _Kind.variable) continue;
          // Only the starting value differs. As with `flutter run`, what is
          // already running keeps its value and the new one waits for a
          // restart, so nothing the person did on the phone is lost.
          final shape = previous.shapes[key];
          if (shape != null && shape == next.shapes[key]) {
            final name = field ?? next.name;
            final label = next.kind == _Kind.variable
                ? name
                : '${next.name}.$name';
            final stamp = next.renewable[key];
            if (renewFields &&
                stamp != null &&
                previous.renewable.containsKey(key)) {
              renewals.add(_Renewal(library, next.name, name, stamp, label));
            } else {
              kept.add(label);
            }
            continue;
          }
          causes.add(
            RestartCause(
              RestartReason.members,
              '$library ${next.name}${field == null ? '' : '.$field'}',
            ),
          );
        }
      }
      // A removed method stays in the running code, where nothing calls it any
      // more. Not so an override, which the framework would go on calling.
      for (final key in oldUnit.bodies.keys) {
        final gone = oldUnit.bodies[key]!;
        if (!newUnit.bodies.containsKey(key) && gone.overrides) {
          causes.add(
            RestartCause(RestartReason.members, '$library ${gone.label}'),
          );
        }
      }
      for (final entryKey in newUnit.bodies.keys) {
        final next = newUnit.bodies[entryKey]!;
        final previous = oldUnit.bodies[entryKey];
        if (addedClasses.contains(next.owner)) continue;
        if (previous == null) {
          if (next.addable) {
            added.add(
              PatchAddition(
                library,
                next.owner,
                next.name,
                'add-${next.owner.isEmpty && next.kind == PatchMemberKind.function ? 'function' : next.kind.name}',
              ),
            );
          } else {
            causes.add(
              RestartCause(RestartReason.members, '$library ${next.label}'),
            );
          }
        } else if (previous.signature != next.signature) {
          causes.add(
            RestartCause(RestartReason.signature, '$library ${next.label}'),
          );
        } else if (previous.body != next.body) {
          changed = true;
          // As with `flutter run`, `main` and an `initState` that has run do
          // not run again: the new code waits for a restart, and holds nothing
          // else back.
          if (next.isEntry(entry) ||
              next.name == 'initState' &&
                  next.features.contains(unsupportedShape)) {
            kept.add('${next.label}()');
            continue;
          }
          final missing = next.features.difference(supported);
          if (missing.isNotEmpty) {
            causes.add(
              RestartCause(
                RestartReason.unsupportedBody,
                '$library ${next.label} (${(missing.toList()..sort()).join(', ')})',
              ),
            );
            continue;
          }
          members.add(next.toMember(library));
        }
      }
    }
    if (causes.isEmpty && renewals.isNotEmpty) {
      _renew(renewals, before, after, supported, entry, members, added, kept);
    }
    if (causes.isNotEmpty) return PatchAnalysis._(causes: causes);
    if (!changed && added.isEmpty) {
      return PatchAnalysis._(members: const [], kept: kept);
    }
    return PatchAnalysis._(members: members, added: added, kept: kept);
  }

  /// Gives running objects the new value of a field that is never assigned:
  /// the patch carries the field as a new one, and replaces every body that
  /// reads it so that it reads the new one. Where a body that reads it cannot
  /// be replaced, the old value is kept and the person is told.
  static void _renew(
    List<_Renewal> renewals,
    Map<String, String> before,
    Map<String, String> after,
    Set<String> supported,
    String entry,
    List<PatchMember> members,
    List<PatchAddition> added,
    List<String> kept,
  ) {
    final units = <String, _Unit>{};
    for (final MapEntry(key: library, value: source) in after.entries) {
      final unit = _Unit.parse(library, source);
      if (unit != null) units[library] = unit;
    }
    final old = <String, _Unit?>{};
    String id(String library, String owner, PatchMemberKind kind, String n) =>
        '$library|$owner|${kind.name}|$n';
    final sent = {
      for (final m in members) id(m.library, m.owner, m.kind, m.name),
    };
    for (final renewal in renewals) {
      final readers = <(String, _Body)>[];
      var possible = true;
      for (final MapEntry(key: library, value: unit) in units.entries) {
        if (renewal.field.startsWith('_') && library != renewal.library) {
          continue;
        }
        final was = old.putIfAbsent(library, () {
          final source = before[library];
          return source == null ? null : _Unit.parse(library, source);
        });
        for (final MapEntry(:key, value: body) in unit.bodies.entries) {
          if (!body.names.contains(renewal.field)) continue;
          // A method added by this save travels with the patch as it is.
          if (was == null || !was.bodies.containsKey(key)) continue;
          // It ran when the object was made, and does not run again.
          if (body.name == 'initState') continue;
          if (body.isEntry(entry) ||
              body.features.difference(supported).isNotEmpty) {
            possible = false;
            continue;
          }
          readers.add((library, body));
        }
      }
      if (!possible) {
        kept.add(renewal.label);
        continue;
      }
      added.add(
        PatchAddition(
          renewal.library,
          renewal.owner,
          renewal.field,
          'add-field',
          stamp: renewal.stamp,
        ),
      );
      for (final (library, body) in readers) {
        if (sent.add(id(library, body.owner, body.kind, body.name))) {
          members.add(body.toMember(library));
        }
      }
    }
  }
}

final class _Renewal {
  const _Renewal(this.library, this.owner, this.field, this.stamp, this.label);
  final String library;
  final String owner;
  final String field;

  /// Differs for each new value, so one is not mistaken for an earlier one.
  final String stamp;
  final String label;
}

/// The outcome of comparing two versions of a project.
final class PatchAnalysis {
  const PatchAnalysis._({
    this.causes = const [],
    this.members = const [],
    this.added = const [],
    this.kept = const [],
    this.isInvalid = false,
  });
  const PatchAnalysis.invalid() : this._(isInvalid: true);

  /// What forces a restart; empty when the save can be patched or ignored.
  final List<RestartCause> causes;

  /// The bodies to replace.
  final List<PatchMember> members;

  /// Declarations added since the running build. The patch carries them; the
  /// running build does not have them.
  final List<PatchAddition> added;

  /// Existing fields and variables whose starting value changed. The running
  /// app keeps the old value until a restart.
  final List<String> kept;

  /// The new source does not parse. The compile reports it and the running
  /// preview stays as it is.
  final bool isInvalid;

  bool get restartRequired => causes.isNotEmpty;
  bool get unchanged =>
      !isInvalid && causes.isEmpty && members.isEmpty && added.isEmpty;
}

/// A declaration added since the running build, as the patch compiler is told
/// about it: `add-class`, `add-method`, `add-getter`, `add-setter`,
/// `add-function`, `add-field` or `add-variable`.
final class PatchAddition {
  const PatchAddition(
    this.library,
    this.owner,
    this.name,
    this.kind, {
    this.stamp,
  });
  final String library;

  /// For a field that stands in for an existing one with a new value.
  final String? stamp;

  /// The class it is added to; empty for a top-level declaration or a class.
  final String owner;
  final String name;
  final String kind;

  String get key => '$library|$owner|$kind|$name';

  Map<String, String> toSpec() => {
    'library': library,
    'owner': owner,
    'kind': kind,
    'name': name,
    'stamp': ?stamp,
  };
  @override
  String toString() => '$kind ${owner.isEmpty ? '' : '$owner.'}$name';
}

final class _Body {
  _Body({
    required this.label,
    required this.signature,
    required this.body,
    required this.features,
    required this.owner,
    required this.name,
    required this.kind,
    required this.names,
    this.addable = false,
    this.overrides = false,
  });

  /// It is, or looks like, an override of something a supertype calls.
  final bool overrides;
  final String label;

  /// Every name written in the body.
  final Set<String> names;

  /// It may be added to running code as a new function: no `super`, and in a
  /// class or at the top level.
  final bool addable;
  final String signature;
  final String body;
  final Set<String> features;
  final String owner;
  final String name;
  final PatchMemberKind kind;

  bool isEntry(String entry) => owner.isEmpty && name == entry;

  PatchMember toMember(String library) => PatchMember(
    library: library,
    owner: owner,
    name: name,
    kind: kind,
    signature: signature,
    body: body,
    features: features,
  );
}

enum _Kind { plainClass, variable, function, other }

/// A top-level declaration, apart from the bodies of its methods.
final class _Declaration {
  _Declaration(
    this.name,
    this.kind,
    this.header, {
    this.plain = const {},
    this.fields = const {},
    this.variables = const [],
    this.shapes = const {},
    this.renewable = const {},
  });
  final String name;

  /// For keys of [shapes] that may take their new value while the app runs, a
  /// stamp of that value.
  final Map<String, String> renewable;

  final _Kind kind;

  /// Everything before the opening brace: modifiers, type parameters, supertypes.
  final String header;

  /// Each member that is not a method with a body, as text: fields and
  /// constructors, keyed so a new one shows as a new key.
  final Map<String, String> plain;

  /// The field name of each key in [plain] that is one field.
  final Map<String, String> fields;

  /// For keys of [plain] that are a field or variable whose starting value may
  /// change under running code: everything about it except that value.
  final Map<String, String> shapes;

  /// For a top-level variable declaration, its names.
  final List<String> variables;
}

final class _Unit {
  _Unit(
    this.library,
    this.skeleton,
    this.bodies,
    this.declarations, {
    this.hasParts = false,
    this.directives = const {},
  });
  final bool hasParts;
  final Set<String> directives;
  final String library;
  final String skeleton;
  final Map<String, _Body> bodies;
  final Map<String, _Declaration> declarations;

  /// Names overridden often enough without `@override` to be taken for one.
  static const _calledByFlutter = {
    'build',
    'createState',
    'initState',
    'dispose',
    'didUpdateWidget',
    'didChangeDependencies',
    'deactivate',
    'activate',
    'reassemble',
    'toString',
    'noSuchMethod',
    'paint',
    'shouldRepaint',
    'performLayout',
  };

  static _Unit? parse(String library, String source) {
    final result = parseString(content: source, throwIfDiagnostics: false);
    if (result.errors.isNotEmpty) return null;
    final unit = result.unit;
    final ranges = <_Range>[];
    final bodies = <String, _Body>{};
    final declarations = <String, _Declaration>{};

    void collect(
      String owner,
      AstNode node,
      FunctionBody body,
      String name,
      PatchMemberKind kind,
      String header, {
      required bool isStatic,
      bool blocked = false,
      bool addable = false,
    }) {
      final range = _bodyRange(body);
      if (range == null) return;
      ranges.add(_Range(node.beginToken, node.endToken));
      final label = owner.isEmpty ? name : '$owner.$name';
      final key = '$owner|${kind.name}|${isStatic ? 's' : 'i'}|$name';
      bodies[key] = _Body(
        label: label,
        signature: _digest(header),
        body: _digest(_text(range.begin, range.end)),
        features: {
          ..._features(body),
          // A shape the patch compiler or the VM cannot take; never supported.
          if (blocked || _usesSuper(body)) unsupportedShape,
        },
        owner: owner,
        name: name,
        kind: kind,
        names: _names(range.begin, range.end),
        overrides:
            _calledByFlutter.contains(name) ||
            node is AnnotatedNode &&
                node.metadata.any((a) => a.name.name == 'override'),
        addable: addable && !_usesSuper(body),
      );
    }

    for (final declaration in unit.declarations) {
      if (declaration is FunctionDeclaration) {
        final function = declaration.functionExpression;
        final body = function.body;
        final kind = declaration.isGetter
            ? PatchMemberKind.getter
            : declaration.isSetter
            ? PatchMemberKind.setter
            : PatchMemberKind.function;
        if (declaration.externalKeyword == null) {
          collect(
            '',
            declaration,
            body,
            declaration.name.lexeme,
            kind,
            _header(declaration.beginToken, body),
            isStatic: true,
            blocked:
                declaration.isSetter ||
                _awkwardParameters(
                  function.parameters,
                  function.typeParameters != null,
                ),
            addable: function.typeParameters == null,
          );
        }
      }
      final owner = _ownerName(declaration);
      final members = _membersOf(declaration);
      if (owner == null) continue;
      for (final member in members) {
        if (member is MethodDeclaration &&
            member.externalKeyword == null &&
            !member.isAbstract &&
            member.operatorKeyword == null) {
          collect(
            owner,
            member,
            member.body,
            member.name.lexeme,
            member.isGetter
                ? PatchMemberKind.getter
                : member.isSetter
                ? PatchMemberKind.setter
                : PatchMemberKind.method,
            _header(member.beginToken, member.body),
            isStatic: member.isStatic,
            blocked:
                member.isSetter ||
                !_patchableOwner(declaration) ||
                _awkwardParameters(
                  member.parameters,
                  member.typeParameters != null,
                ),
            addable: _plainClass(declaration) && member.typeParameters == null,
          );
        }
      }
    }
    ranges.sort((a, b) => a.begin.offset.compareTo(b.begin.offset));
    final out = StringBuffer();
    var index = 0;
    Token? token = unit.beginToken;
    while (token != null && token.type != TokenType.EOF) {
      if (index < ranges.length && token.offset == ranges[index].begin.offset) {
        final end = ranges[index].end;
        while (token != null && token != end) {
          token = token.next;
        }
        token = token?.next;
        index++;
        continue;
      }
      out.write('${token.lexeme} ');
      token = token.next;
    }
    final skeleton = out.toString();
    final starts = {for (final r in ranges) r.begin.offset: r};
    for (final declaration in unit.declarations) {
      switch (declaration) {
        case TopLevelVariableDeclaration(:final variables):
          final text = _text(declaration.beginToken, declaration.endToken);
          for (final v in variables.variables) {
            final name = v.name.lexeme;
            declarations['\u0003$name'] = _Declaration(
              name,
              _Kind.variable,
              '',
              plain: {'v': text},
              variables: [name],
              shapes: {'v': ?_shape(declaration.beginToken, variables, v)},
            );
          }
        case FunctionDeclaration(:final name):
          declarations['\u0002${name.lexeme}${declaration.isSetter ? '=' : ''}'] =
              _Declaration(name.lexeme, _Kind.function, '');
        case ClassDeclaration(:final name, :final members)
            when _plainClass(declaration):
          final plain = <String, String>{};
          final fields = <String, String>{};
          final shapes = <String, String>{};
          final renewable = <String, String>{};
          // A const instance holds its field values as constants, which
          // running code cannot keep apart from the new ones.
          final hasConst = members.any(
            (m) => m is ConstructorDeclaration && m.constKeyword != null,
          );
          for (final member in members) {
            if (member is MethodDeclaration &&
                _bodyRange(member.body) != null) {
              if (member.operatorKeyword == null &&
                  member.externalKeyword == null &&
                  !member.isAbstract) {
                continue; // A body, compared on its own.
              }
            }
            final text = _text(member.beginToken, member.endToken);
            switch (member) {
              case FieldDeclaration(fields: final list):
                for (final v in list.variables) {
                  final key = 'f|${member.isStatic}|${v.name.lexeme}';
                  plain[key] = text;
                  fields[key] = v.name.lexeme;
                  if (member.isStatic || !hasConst) {
                    final shape = _shape(member.beginToken, list, v);
                    if (shape != null) shapes[key] = shape;
                    if (shape != null && _isPlainData(member, list, v)) {
                      final value = v.initializer!;
                      renewable[key] = _digest(
                        _text(value.beginToken, value.endToken),
                      ).substring(0, 16);
                    }
                  }
                }
              case ConstructorDeclaration(name: final ctor):
                plain['c|${ctor?.lexeme ?? ''}'] = text;
              case MethodDeclaration(name: final method):
                plain['m|${method.lexeme}|${member.isGetter}|${member.isSetter}'] =
                    text;
            }
          }
          declarations[name.lexeme] = _Declaration(
            name.lexeme,
            _Kind.plainClass,
            _headerText(declaration),
            plain: plain,
            fields: fields,
            shapes: shapes,
            renewable: renewable,
          );
        default:
          final owner = _ownerName(declaration);
          if (owner == null) continue;
          declarations[owner] = _Declaration(
            owner,
            _Kind.other,
            _sliceSkeleton(declaration, starts),
          );
      }
    }
    final hasParts = unit.directives.any(
      (d) => d is PartDirective || d is PartOfDirective,
    );
    final directives = {
      for (final d in unit.directives) _text(d.beginToken, d.endToken),
    };
    return _Unit(
      library,
      skeleton,
      bodies,
      declarations,
      hasParts: hasParts,
      directives: directives,
    );
  }

  /// Everything about [variable] but its starting value, or null where a new
  /// value cannot wait for a restart: a constant is copied into the code that
  /// reads it, and a type worked out from the value may change with it.
  static String? _shape(
    Token begin,
    VariableDeclarationList list,
    VariableDeclaration variable,
  ) {
    final value = variable.initializer;
    if (value == null || list.isConst) return null;
    var type = '';
    if (list.type == null) {
      final inferred = switch (value) {
        IntegerLiteral() => 'int',
        DoubleLiteral() => 'double',
        BooleanLiteral() => 'bool',
        StringLiteral() => 'String',
        PrefixExpression(operand: IntegerLiteral()) => 'int',
        PrefixExpression(operand: DoubleLiteral()) => 'double',
        _ => null,
      };
      if (inferred == null) return null;
      type = inferred;
    }
    // Annotations, modifiers and the written type come before the first name.
    final first = list.variables.first.name;
    final head = StringBuffer();
    for (Token? t = begin; t != null && t != first; t = t.next) {
      head.write('${t.lexeme} ');
    }
    return '$head$type ${variable.name.lexeme}';
  }

  /// A field that is never assigned and holds written-out data, such as a
  /// list of titles or of pages. Anything the app may have changed, or an
  /// object it made such as a controller, is left alone.
  static bool _isPlainData(
    FieldDeclaration member,
    VariableDeclarationList list,
    VariableDeclaration variable,
  ) {
    if (member.isStatic ||
        !list.isFinal ||
        list.lateKeyword != null ||
        member.metadata.isNotEmpty) {
      return false;
    }
    return switch (variable.initializer) {
      ListLiteral() || SetOrMapLiteral() || Literal() => true,
      PrefixExpression(operand: Literal()) => true,
      InstanceCreationExpression(:final keyword) => keyword?.lexeme == 'const',
      _ => false,
    };
  }

  /// The names written from [begin] to [end], those inside strings included.
  static Set<String> _names(Token begin, Token end) {
    final names = <String>{};
    for (Token? t = begin; t != null; t = t.next) {
      if (t.type == TokenType.IDENTIFIER) names.add(t.lexeme);
      if (t == end) break;
    }
    return names;
  }

  static String _sliceSkeleton(
    CompilationUnitMember member,
    Map<int, _Range> starts,
  ) {
    final out = StringBuffer();
    Token? token = member.beginToken;
    final end = member.endToken;
    while (token != null) {
      final range = starts[token.offset];
      if (range != null) {
        final stop = range.end;
        while (token != null && token != stop) {
          token = token.next;
        }
      } else {
        out.write('${token.lexeme} ');
      }
      if (token == end) break;
      token = token?.next;
    }
    return out.toString();
  }

  static String _headerText(CompilationUnitMember declaration) {
    final out = StringBuffer();
    Token? token = declaration.beginToken;
    while (token != null && token.type != TokenType.OPEN_CURLY_BRACKET) {
      out.write('${token.lexeme} ');
      if (token == declaration.endToken) break;
      token = token.next;
    }
    return out.toString();
  }

  static String? _ownerName(CompilationUnitMember declaration) =>
      switch (declaration) {
        ClassDeclaration(:final name) => name.lexeme,
        MixinDeclaration(:final name) => name.lexeme,
        EnumDeclaration(:final name) => name.lexeme,
        ExtensionDeclaration(:final name) => name?.lexeme ?? '',
        ExtensionTypeDeclaration(:final name) => name.lexeme,
        FunctionDeclaration(:final name) => '\u0002${name.lexeme}',
        TopLevelVariableDeclaration() => '\u0003${declaration.offset}',
        ClassTypeAlias(:final name) => name.lexeme,
        GenericTypeAlias(:final name) => name.lexeme,
        FunctionTypeAlias(:final name) => name.lexeme,
        _ => '\u0004${declaration.offset}',
      };

  static List<ClassMember> _membersOf(CompilationUnitMember declaration) =>
      switch (declaration) {
        ClassDeclaration(:final members) => members,
        MixinDeclaration(:final members) => members,
        EnumDeclaration(:final members) => members,
        ExtensionDeclaration(:final members) => members,
        ExtensionTypeDeclaration(:final members) => members,
        _ => const [],
      };

  static _Range? _bodyRange(FunctionBody body) => switch (body) {
    BlockFunctionBody(:final block) => _Range(block.beginToken, block.endToken),
    ExpressionFunctionBody(:final functionDefinition, :final semicolon) =>
      _Range(functionDefinition, semicolon ?? body.endToken),
    _ => null,
  };

  /// Everything before the body, plus how it is marked: `async`, `sync*`.
  static String _header(Token begin, FunctionBody body) {
    final out = StringBuffer();
    final stop = _bodyRange(body)!.begin;
    for (Token? t = begin; t != null && t != stop; t = t.next) {
      out.write('${t.lexeme} ');
    }
    if (body.keyword != null) out.write('${body.keyword!.lexeme} ');
    if (body.star != null) out.write('*');
    return out.toString();
  }

  static String _text(Token begin, Token end) {
    final out = StringBuffer();
    for (Token? t = begin; t != null; t = t.next) {
      out.write('${t.lexeme} ');
      if (t == end) break;
    }
    return out.toString();
  }

  static String _digest(String text) =>
      sha256.convert(utf8.encode(text)).toString();

  /// Classes and enums can be patched. Generic classes, mixins and extensions
  /// cannot: the replacement body is a function outside the class.
  /// A class whose added members and fields can be carried by a patch: no type
  /// parameters and no mixins.
  static bool _plainClass(CompilationUnitMember declaration) =>
      declaration is ClassDeclaration &&
      declaration.typeParameters == null &&
      declaration.withClause == null;

  static bool _patchableOwner(CompilationUnitMember declaration) =>
      (declaration is ClassDeclaration && declaration.typeParameters == null) ||
      (declaration is EnumDeclaration && declaration.typeParameters == null);

  /// Optional and named parameters, and type parameters, are not replaced yet.
  static bool _awkwardParameters(FormalParameterList? list, bool generic) =>
      generic ||
      (list?.parameters.any((p) => !p.isRequiredPositional) ?? false);

  static bool _usesSuper(FunctionBody body) {
    final finder = _SuperFinder();
    body.accept(finder);
    return finder.found;
  }

  static Set<String> _features(FunctionBody body) {
    final expression = switch (body) {
      ExpressionFunctionBody(:final expression) => expression,
      BlockFunctionBody(:final block) =>
        block.statements.length == 1 &&
                block.statements.single is ReturnStatement
            ? (block.statements.single as ReturnStatement).expression
            : null,
      _ => null,
    };
    final features = <String>{};
    if (body.isAsynchronous) features.add(PatchFeature.asynchronous);
    if (body.isGenerator) features.add(PatchFeature.generator);
    if (expression is SimpleStringLiteral && features.isEmpty) {
      return {PatchFeature.literalReturn};
    }
    if (expression is InstanceCreationExpression &&
        features.isEmpty &&
        expression.keyword?.lexeme == 'const' &&
        expression.constructorName.type.name.lexeme == 'Text' &&
        expression.constructorName.name == null &&
        expression.argumentList.arguments.length == 1 &&
        expression.argumentList.arguments.single is SimpleStringLiteral) {
      return {PatchFeature.constTextReturn};
    }
    features.add(PatchFeature.generalBody);
    final finder = _ClosureFinder();
    body.accept(finder);
    if (finder.found) features.add(PatchFeature.closure);
    return features;
  }
}

final class _Range {
  const _Range(this.begin, this.end);
  final Token begin;
  final Token end;
}

final class _SuperFinder extends RecursiveAstVisitor<void> {
  bool found = false;
  @override
  void visitSuperExpression(SuperExpression node) {
    found = true;
  }
}

final class _ClosureFinder extends RecursiveAstVisitor<void> {
  bool found = false;
  @override
  void visitFunctionExpression(FunctionExpression node) {
    found = true;
    super.visitFunctionExpression(node);
  }

  @override
  void visitFunctionDeclarationStatement(FunctionDeclarationStatement node) {
    found = true;
    super.visitFunctionDeclarationStatement(node);
  }
}
