import 'dart:typed_data';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'patch_coordinator.dart';

/// What the custom engine has to offer. It is the whole native surface a patch
/// needs; nothing here runs the project's `main()`.
abstract interface class EnginePatchChannel {
  /// The body features the engine can replace. Anything else must not be sent.
  Set<String> get features;

  /// Loads [module] under the library names it was compiled with, running
  /// nothing. Returns a handle for [validate] and [apply].
  Future<int> loadModule(Uint8List module);

  /// The name the loaded module carries. A patch is only applied from the
  /// module its verdict names.
  Future<String> moduleName(int module);

  /// Checks every member against the code loaded as [base] and the loaded
  /// module: the method exists, its signature matches, it is not running, the
  /// module holds its replacement. Changes nothing. Returns the problems, empty
  /// when fine.
  Future<List<String>> validate(
    int module,
    List<PatchMember> members, {
    required String base,
  });

  /// Replaces every member at once, or none. Returns a token for [revert].
  Future<int> apply(
    int module,
    List<PatchMember> members, {
    required String base,
  });

  /// Puts back the bodies [token] replaced. Fields of objects stay as they are.
  Future<void> revert(int token);
}

/// A [PatchTarget] over the engine's native channel. It adds the rules the
/// coordinator relies on: nothing changes before [PreparedPatch.apply], one
/// patch is outstanding at a time, and each handle works once.
final class EnginePatchTarget implements PatchTarget {
  EnginePatchTarget(this.channel);
  final EnginePatchChannel channel;
  bool _outstanding = false;

  @override
  Set<String> get features => channel.features;

  @override
  Future<PreparedPatch> prepare(ReloadPatch patch, Uint8List module) async {
    if (_outstanding) throw const PatchRejected('another patch is pending');
    final unsupported = patch.features.difference(channel.features);
    if (unsupported.isNotEmpty) {
      throw PatchRejected('engine cannot replace ${unsupported.join(', ')}');
    }
    _outstanding = true;
    try {
      final handle = await channel.loadModule(module);
      if (await channel.moduleName(handle) != patch.targetModule) {
        throw const PatchRejected('module is not the one the patch names');
      }
      final problems = await channel.validate(
        handle,
        patch.members,
        base: patch.baseModule,
      );
      if (problems.isNotEmpty) throw PatchRejected(problems.first);
      return _Prepared(this, handle, patch);
    } on Object {
      _outstanding = false;
      rethrow;
    }
  }
}

final class _Prepared implements PreparedPatch {
  _Prepared(this._target, this._module, this._patch);
  final EnginePatchTarget _target;
  final int _module;
  final ReloadPatch _patch;
  bool _done = false;

  void _finish() {
    if (_done) throw StateError('patch already used');
    _done = true;
    _target._outstanding = false;
  }

  @override
  Future<AppliedPatch> apply() async {
    _finish();
    return _Applied(
      _target.channel,
      await _target.channel.apply(
        _module,
        _patch.members,
        base: _patch.baseModule,
      ),
    );
  }

  @override
  Future<void> discard() async {
    if (!_done) _finish();
  }
}

final class _Applied implements AppliedPatch {
  _Applied(this._channel, this._token);
  final EnginePatchChannel _channel;
  final int _token;
  bool _reverted = false;

  @override
  Future<void> revert() async {
    if (_reverted) throw StateError('patch already reverted');
    _reverted = true;
    await _channel.revert(_token);
  }
}
