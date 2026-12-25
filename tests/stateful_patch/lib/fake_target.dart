import 'dart:typed_data';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

typedef Body = Object? Function(List<Object?> arguments);

/// The project's code as a table of method bodies. Widgets in the tests call
/// through it, so replacing an entry is what replacing a method body does to
/// every object that already exists. This stands in for the custom engine,
/// which is not part of these tests.
final class Code implements PatchTarget {
  Code(Map<String, Body> bodies, {Set<String>? features})
    : _bodies = {...bodies},
      features = features ?? PatchFeature.all;
  final Map<String, Body> _bodies;
  @override
  final Set<String> features;
  final modules = <String, Map<String, Body>>{};

  Object? call(String name, [List<Object?> arguments = const []]) =>
      _bodies[name]!(arguments);

  /// A tear-off, as `onPressed: code.callback('Home.tap')` captures.
  Object? Function() callback(String name) =>
      () => _bodies[name]!(const []);

  static String key(String name) {
    final dot = name.indexOf('.');
    return 'package:app/main.dart|${name.substring(0, dot)}|method|${name.substring(dot + 1)}';
  }

  @override
  Future<PreparedPatch> prepare(ReloadPatch patch, Uint8List module) async {
    final code = modules[patch.targetModule];
    if (code == null) throw const PatchRejected('module is not loaded');
    final replacements = <String, Body>{};
    for (final member in patch.members) {
      final name = '${member.owner}.${member.name}';
      if (!_bodies.containsKey(name)) throw PatchRejected('no loaded $name');
      final body = code[name];
      if (body == null) throw PatchRejected('patch lacks $name');
      replacements[name] = body;
    }
    return _Prepared(this, replacements);
  }
}

final class _Prepared implements PreparedPatch {
  _Prepared(this.code, this.replacements);
  final Code code;
  final Map<String, Body> replacements;
  @override
  Future<AppliedPatch> apply() async {
    final previous = {for (final k in replacements.keys) k: code._bodies[k]!};
    code._bodies.addAll(replacements);
    return _Applied(code, previous);
  }

  @override
  Future<void> discard() async {}
}

final class _Applied implements AppliedPatch {
  _Applied(this.code, this.previous);
  final Code code;
  final Map<String, Body> previous;
  @override
  Future<void> revert() async => code._bodies.addAll(previous);
}

String _hex(String s) => s.padRight(64, '0');

/// A chain of builds. Each [next] stages the bodies for the following save and
/// returns the patch that moves the running code to them.
final class Saves {
  Saves(this.code);
  final Code code;
  var _n = 0;
  String get digest => _hex(_n == 0 ? 'a' : 'b$_n');
  String get module => _n == 0 ? 'm0' : 'm$_n';

  /// The save just staged did not take; the next one builds on the same base.
  void discardLast() => _n--;

  PatchVerdict next(Map<String, Body> changed) {
    final base = digest;
    final baseModule = module;
    _n++;
    code.modules[module] = changed;
    return PatchAvailable(
      ReloadPatch(
        base: base,
        target: digest,
        baseModule: baseModule,
        targetModule: module,
        members: [
          for (final name in changed.keys)
            PatchMember(
              library: 'package:app/main.dart',
              owner: name.split('.').first,
              name: name.split('.').last,
              kind: PatchMemberKind.method,
              signature: _hex('e'),
              body: _hex('c$_n'),
              features: const {PatchFeature.generalBody},
            ),
        ],
      ),
    );
  }
}
