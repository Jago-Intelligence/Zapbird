import 'dart:async';
import 'dart:typed_data';
import 'package:zapbird_protocol/zapbird_protocol.dart';

/// The engine's in-place replacement of interpreted method bodies. The real one
/// wraps the custom runtime; it is not part of the standard engine.
abstract interface class PatchTarget {
  /// The body features this runtime can replace.
  Set<String> get features;

  /// Loads [module] without running anything and checks every member of [patch]
  /// against the loaded code. Nothing changes. Returns a handle for [apply], or
  /// throws [PatchRejected] and leaves the loaded code as it was.
  Future<PreparedPatch> prepare(ReloadPatch patch, Uint8List module);
}

/// A patch the runtime checked and holds ready.
abstract interface class PreparedPatch {
  /// Replaces every member at once. After it returns, all of them run the new
  /// code; if it throws, none do.
  Future<AppliedPatch> apply();

  /// Drops a patch that will not be applied.
  Future<void> discard();
}

/// A patch in effect. [revert] restores the previous bodies and keeps the
/// fields of every object as they are now.
abstract interface class AppliedPatch {
  Future<void> revert();
}

/// The runtime refused a patch before changing anything, such as a method that
/// is running right now or a signature that does not match.
final class PatchRejected implements Exception {
  const PatchRejected(this.message);
  final String message;
  @override
  String toString() => 'PatchRejected: $message';
}

enum PatchOutcome {
  /// The new bodies run and the tree was rebuilt.
  applied,

  /// Nothing the running code depends on changed.
  unchanged,

  /// The running code must be replaced the usual way.
  restartRequired,

  /// The patch failed and the previous code is running again.
  failed,
}

final class PatchResult {
  const PatchResult(this.outcome, {this.causes = const [], this.error});
  final PatchOutcome outcome;
  final List<RestartCause> causes;
  final Object? error;

  @override
  String toString() => '${outcome.name}${causes.isEmpty ? '' : ' $causes'}';
}

/// Applies patches to the project that is running, one at a time and in order.
///
/// It owns what is true of the running code: the digest of the build the patched
/// bodies came from. A patch made against another build is never applied. The
/// session, the root widget and the entry function are not touched: the only
/// effect on Flutter is [reassemble], called after the bodies were replaced.
final class PatchCoordinator {
  PatchCoordinator({
    required this.target,
    required this.reassemble,
    required String digest,
    String? module,
  }) : _digest = digest,
       _module = module,
       root = digest;
  final PatchTarget target;

  /// The build whose module the running objects came from: the one the project
  /// was last loaded from, which patches are compiled against.
  final String root;

  /// Rebuilds the running widget tree in place, as `reassembleApplication`
  /// does. State objects stay.
  final Future<void> Function() reassemble;
  String _digest;
  String? _module;
  Future<void> _queue = Future.value();
  final _applied = <AppliedPatch>[];

  /// The build whose code is running.
  String get digest => _digest;

  /// The module of that build, when it is known.
  String? get module => _module;
  int get patchesApplied => _applied.length;

  /// How many patches can still be undone. Older ones are forgotten, since each
  /// holds the bodies it replaced.
  static const maxHistory = 16;

  /// Applies [verdict] and, when it is a patch, [module], the code it names.
  /// Calls are serialized so overlapping saves cannot interleave.
  Future<PatchResult> apply(PatchVerdict verdict, Uint8List Function() module) {
    final result = _queue.then((_) => _apply(verdict, module));
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<PatchResult> _apply(
    PatchVerdict verdict,
    Uint8List Function() module,
  ) async {
    switch (verdict) {
      case PatchUnchanged():
        return const PatchResult(PatchOutcome.unchanged);
      case RestartRequired(:final causes):
        return PatchResult(PatchOutcome.restartRequired, causes: causes);
      case PatchAvailable(:final patch):
        return _applyPatch(patch, module);
    }
  }

  Future<PatchResult> _applyPatch(
    ReloadPatch patch,
    Uint8List Function() module,
  ) async {
    PatchResult restart(RestartReason reason, String where) => PatchResult(
      PatchOutcome.restartRequired,
      causes: [RestartCause(reason, where)],
    );
    // Which build the phone runs is told by its digest. The patch's base module
    // is the one the running objects came from, which does not change as patches
    // are applied.
    if (patch.base != _digest) {
      return restart(RestartReason.staleBase, patch.base);
    }
    final unsupported = patch.features.difference(target.features);
    if (unsupported.isNotEmpty) {
      return restart.call(
        RestartReason.unsupportedBody,
        (unsupported.toList()..sort()).join(', '),
      );
    }
    final PreparedPatch prepared;
    try {
      prepared = await target.prepare(patch, module());
    } on PatchRejected catch (error) {
      // Nothing changed, so the running preview is exactly as it was.
      return restart(RestartReason.runtimeRejected, error.message);
    } on Object catch (error) {
      return PatchResult(PatchOutcome.failed, error: error);
    }
    final AppliedPatch applied;
    try {
      applied = await prepared.apply();
    } on Object catch (error) {
      await _quietly(prepared.discard);
      return PatchResult(PatchOutcome.failed, error: error);
    }
    try {
      await reassemble();
    } on Object catch (error) {
      // The new bodies could not draw. Put the old ones back so the screen the
      // user has keeps working, then draw it again.
      try {
        await applied.revert();
        await reassemble();
      } on Object catch (inner) {
        return PatchResult(
          PatchOutcome.restartRequired,
          causes: [RestartCause(RestartReason.unrecoverable, '$inner')],
          error: error,
        );
      }
      return PatchResult(PatchOutcome.failed, error: error);
    }
    _applied.add(applied);
    if (_applied.length > maxHistory) _applied.removeAt(0);
    _digest = patch.target;
    _module = patch.targetModule;
    return const PatchResult(PatchOutcome.applied);
  }

  /// Undoes the most recent patch and draws the tree again. Fields stay.
  Future<bool> undo({
    required String previousDigest,
    required String previousModule,
  }) {
    final done = _queue.then((_) async {
      if (_applied.isEmpty) return false;
      await _applied.last.revert();
      _applied.removeLast();
      _digest = previousDigest;
      _module = previousModule;
      await reassemble();
      return true;
    });
    _queue = done.then<void>((_) {}, onError: (Object _) {});
    return done;
  }

  Future<void> _quietly(Future<void> Function() action) async {
    try {
      await action();
    } on Object {
      // Already failing; the first error is the one that matters.
    }
  }
}
