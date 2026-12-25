import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

import 'support/patch_target_conformance.dart';

/// A table of method bodies behind the native channel's contract.
final class _Channel implements EnginePatchChannel {
  final bodies = <String, Object?>{'A.x': 'old', 'B.y': 'old'};
  final staged = <String, Object?>{};
  final running = <String>{};
  final modules = <int, Map<String, Object?>>{};
  final undo = <int, Map<String, Object?>>{};
  var _next = 1;
  @override
  Set<String> get features => {
    PatchFeature.literalReturn,
    PatchFeature.constTextReturn,
  };

  @override
  Future<String> moduleName(int module) async => 'm2';

  String _name(PatchMember m) => '${m.owner}.${m.name}';

  @override
  Future<int> loadModule(Uint8List module) async {
    modules[_next] = {...staged};
    return _next++;
  }

  @override
  Future<List<String>> validate(
    int module,
    List<PatchMember> members, {
    required String base,
  }) async => [
    for (final m in members)
      if (!bodies.containsKey(_name(m)))
        'no loaded ${_name(m)}'
      else if (running.contains(_name(m)))
        '${m.name} is running'
      else if (!modules[module]!.containsKey(_name(m)))
        'module lacks ${_name(m)}',
  ];

  @override
  Future<int> apply(
    int module,
    List<PatchMember> members, {
    required String base,
  }) async {
    final token = _next++;
    undo[token] = {for (final m in members) _name(m): bodies[_name(m)]};
    for (final m in members) {
      bodies[_name(m)] = modules[module]![_name(m)];
    }
    return token;
  }

  @override
  Future<void> revert(int token) async => bodies.addAll(undo.remove(token)!);
}

final class _Harness implements ConformanceHarness {
  _Harness() : channel = _Channel() {
    target = EnginePatchTarget(channel);
  }
  final _Channel channel;
  @override
  late final PatchTarget target;
  @override
  Object? call(String member) => channel.bodies[member];
  @override
  ReloadPatch stage(Map<String, Object?> bodies) {
    channel.staged
      ..clear()
      ..addAll(bodies);
    return patch(bodies.keys, {PatchFeature.literalReturn});
  }

  @override
  void markRunning(String member) => channel.running.add(member);
}

void main() {
  group(
    'EnginePatchTarget over the channel contract',
    () => conformance(_Harness.new),
  );
}
