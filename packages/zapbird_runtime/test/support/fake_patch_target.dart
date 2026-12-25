import 'dart:typed_data';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

/// A [PatchTarget] over a table of method bodies, standing in for the engine.
/// It has the engine's contract: prepare checks everything and changes nothing,
/// apply swaps every body or none, revert puts the previous ones back. Objects
/// are never touched, which is what in-place replacement guarantees.
final class FakeTarget implements PatchTarget {
  FakeTarget(this.bodies, {Set<String>? features})
    : features = features ?? PatchFeature.all;
  final Map<String, Object? Function()> bodies;
  @override
  final Set<String> features;

  /// The code a module name stands for: member key to new body.
  final modules = <String, Map<String, Object? Function()>>{};
  final active = <String>{};
  var prepared = 0;
  var applyFails = false;

  @override
  Future<PreparedPatch> prepare(ReloadPatch patch, Uint8List module) async {
    final code = modules[patch.targetModule];
    if (code == null) throw const PatchRejected('module is not loaded');
    for (final member in patch.members) {
      if (!bodies.containsKey(member.key)) {
        throw PatchRejected('no loaded ${member.key}');
      }
      if (active.contains(member.key)) {
        throw PatchRejected('${member.name} is running');
      }
      if (!code.containsKey(member.key)) {
        throw PatchRejected('patch lacks ${member.key}');
      }
    }
    prepared++;
    return _Prepared(this, {
      for (final m in patch.members) m.key: code[m.key]!,
    });
  }
}

final class _Prepared implements PreparedPatch {
  _Prepared(this.target, this.replacements);
  final FakeTarget target;
  final Map<String, Object? Function()> replacements;
  @override
  Future<AppliedPatch> apply() async {
    if (target.applyFails) throw StateError('apply failed');
    final previous = {for (final k in replacements.keys) k: target.bodies[k]!};
    target.bodies.addAll(replacements);
    return _Applied(target, previous);
  }

  @override
  Future<void> discard() async {}
}

final class _Applied implements AppliedPatch {
  _Applied(this.target, this.previous);
  final FakeTarget target;
  final Map<String, Object? Function()> previous;
  @override
  Future<void> revert() async => target.bodies.addAll(previous);
}

ReloadPatch patchFor(
  List<String> keys, {
  String base = 'a',
  String target = 'b',
  String baseModule = 'm1',
  String targetModule = 'm2',
  Set<String> features = const {PatchFeature.generalBody},
}) {
  String hex(String s) => s.padRight(64, '0');
  return ReloadPatch(
    base: hex(base),
    target: hex(target),
    baseModule: baseModule,
    targetModule: targetModule,
    members: [
      for (final key in keys)
        PatchMember(
          library: 'package:app/main.dart',
          owner: key.split('.').first,
          name: key.split('.').last,
          kind: PatchMemberKind.method,
          signature: hex('e'),
          body: hex('c$target'),
          features: features,
        ),
    ],
  );
}

String keyOf(String owner, String name) =>
    'package:app/main.dart|$owner|method|$name';
