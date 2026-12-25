import 'contract_exception.dart';
import 'json_fields.dart';
import 'protocol_limits.dart';

/// Why a save cannot be applied to the code that is running.
enum RestartReason {
  /// A library was added or removed, or an import changed.
  libraries,

  /// A class, mixin, enum, extension, typedef or top-level value changed shape.
  declarations,

  /// A field, constructor or other member that existing objects were built from
  /// changed.
  members,

  /// A method's signature (parameters, return type, modifiers) changed.
  signature,

  /// The entry function changed. It does not run again.
  entrypoint,

  /// A pubspec, asset or define changed.
  project,

  /// The running build is not the one this patch was made against.
  staleBase,

  /// The runner does not support a feature the changed bodies use.
  unsupportedBody,

  /// The runtime refused the patch when it validated or applied it.
  runtimeRejected,

  /// The patch was not applied for a reason the runtime could not undo.
  unrecoverable;

  static final _byName = {for (final value in values) value.name: value};
  static RestartReason parse(Object? input) {
    final value = input is String ? _byName[input] : null;
    if (value == null)
      throw const ContractException(ContractError.invalidValue);
    return value;
  }
}

/// One thing that forces a restart, with where it was found.
final class RestartCause {
  const RestartCause(this.reason, this.where);
  final RestartReason reason;

  /// A library, `Owner.member`, or file; short and safe to show.
  final String where;

  factory RestartCause.fromJson(Object? input) {
    final json = objectFields(input, {'reason', 'where'});
    return RestartCause(
      RestartReason.parse(json['reason']),
      stringField(json['where'], RegExp(r'^[^\x00-\x1f\x7f]{0,256}$')),
    );
  }
  Map<String, Object?> toJson() => {'reason': reason.name, 'where': where};
  @override
  String toString() => '${reason.name} at $where';
}

/// What a method body needs from the runtime in order to be replaced.
abstract final class PatchFeature {
  static const literalReturn = 'literal-return';
  static const constTextReturn = 'const-text-return';
  static const generalBody = 'general-body';
  static const closure = 'closure';
  static const asynchronous = 'async';
  static const generator = 'generator';
  static const all = {
    literalReturn,
    constTextReturn,
    generalBody,
    closure,
    asynchronous,
    generator,
  };
}

enum PatchMemberKind { method, getter, setter, function }

/// One loaded method whose body is replaced. The class, the object and its
/// fields stay; only the code behind [owner].[name] changes.
final class PatchMember {
  const PatchMember({
    required this.library,
    required this.owner,
    required this.name,
    required this.kind,
    required this.signature,
    required this.body,
    required this.features,
  });

  /// `package:app/main.dart`.
  final String library;

  /// The class, mixin, enum or extension; empty for a top-level function.
  final String owner;
  final String name;
  final PatchMemberKind kind;

  /// A digest of the parameters, return type and modifiers. It is equal in the
  /// loaded code and in the patch, or the member is not patchable.
  final String signature;

  /// A digest of the new body.
  final String body;
  final Set<String> features;

  String get key => '$library|$owner|${kind.name}|$name';

  factory PatchMember.fromJson(Object? input) {
    final json = objectFields(input, {
      'library',
      'owner',
      'name',
      'kind',
      'signature',
      'body',
      'features',
    });
    final kind = PatchMemberKind.values.asNameMap()[json['kind']];
    final features = json['features'];
    if (kind == null ||
        features is! List<Object?> ||
        features.isEmpty ||
        features.length > PatchFeature.all.length) {
      throw const ContractException(ContractError.invalidValue);
    }
    final names = <String>{};
    for (final feature in features) {
      if (feature is! String || !PatchFeature.all.contains(feature)) {
        throw const ContractException(ContractError.invalidValue);
      }
      names.add(feature);
    }
    final identifier = RegExp(r'^[a-zA-Z_$][a-zA-Z0-9_$]{0,127}$');
    return PatchMember(
      library: stringField(
        json['library'],
        RegExp(r'^package:[a-z][a-z0-9_]{0,63}/[a-zA-Z0-9_/]{1,200}\.dart$'),
      ),
      owner: stringField(
        json['owner'],
        RegExp(r'^(?:[a-zA-Z_$][a-zA-Z0-9_$]{0,127})?$'),
      ),
      name: stringField(json['name'], identifier),
      kind: kind,
      signature: stringField(json['signature'], RegExp(r'^[a-f0-9]{64}$')),
      body: stringField(json['body'], RegExp(r'^[a-f0-9]{64}$')),
      features: names,
    );
  }

  Map<String, Object?> toJson() => {
    'library': library,
    'owner': owner,
    'name': name,
    'kind': kind.name,
    'signature': signature,
    'body': body,
    'features': features.toList()..sort(),
  };
}

/// Replacement code for loaded methods, made against one running build.
///
/// The code itself is the compiled module named by [target]; the patch says
/// which methods of the loaded module [base] it replaces.
final class ReloadPatch {
  ReloadPatch._(
    this.base,
    this.target,
    this.baseModule,
    this.targetModule,
    this.module,
    this.size,
    this.members,
  );
  final String base;
  final String target;

  /// The module whose classes the running objects came from: the one the project
  /// was last loaded from, whatever patches were applied since.
  final String baseModule;
  final String targetModule;

  /// The digest and size of the patch module to download for this patch. Absent
  /// when the module is the whole build named by [target].
  final String? module;
  final int? size;
  final List<PatchMember> members;

  factory ReloadPatch({
    required String base,
    required String target,
    required String baseModule,
    required String targetModule,
    required List<PatchMember> members,
    String? module,
    int? size,
  }) => ReloadPatch.fromJson({
    'schemaVersion': ProtocolLimits.schemaVersion,
    'base': base,
    'target': target,
    'baseModule': baseModule,
    'targetModule': targetModule,
    if (module != null) 'module': module,
    if (size != null) 'size': size,
    'members': [for (final member in members) member.toJson()],
  });

  factory ReloadPatch.fromJson(Object? input) {
    final hasModule =
        input is Map<String, Object?> && input.containsKey('module');
    final json = objectFields(input, {
      'schemaVersion',
      'base',
      'target',
      'baseModule',
      'targetModule',
      if (hasModule) 'module',
      if (hasModule) 'size',
      'members',
    });
    schemaVersion(json['schemaVersion']);
    final members = json['members'];
    if (members is! List<Object?> ||
        members.isEmpty ||
        members.length > ProtocolLimits.maxPatchMembers) {
      throw const ContractException(ContractError.limitExceeded);
    }
    final parsed = [for (final member in members) PatchMember.fromJson(member)];
    // Two replacements for one method have no defined order.
    if (parsed.map((member) => member.key).toSet().length != parsed.length) {
      throw const ContractException(ContractError.invalidValue);
    }
    final digest = RegExp(r'^[a-f0-9]{64}$');
    final module = RegExp(r'^[a-z0-9]{1,64}$');
    final base = stringField(json['base'], digest);
    final target = stringField(json['target'], digest);
    if (base == target)
      throw const ContractException(ContractError.invalidValue);
    return ReloadPatch._(
      base,
      target,
      stringField(json['baseModule'], module),
      stringField(json['targetModule'], module),
      hasModule ? stringField(json['module'], digest) : null,
      hasModule
          ? integerField(
              json['size'],
              1,
              ProtocolLimits.maxBytecodeArtifactBytes,
            )
          : null,
      List.unmodifiable(parsed),
    );
  }

  Set<String> get features => {for (final m in members) ...m.features};

  Map<String, Object?> toJson() => {
    'schemaVersion': ProtocolLimits.schemaVersion,
    'base': base,
    'target': target,
    'baseModule': baseModule,
    'targetModule': targetModule,
    if (module != null) 'module': module,
    if (size != null) 'size': size,
    'members': [for (final member in members) member.toJson()],
  };
}

/// What the server decided about a save: a patch to apply, a restart, nothing
/// to do, or that the new code does not build.
sealed class PatchVerdict {
  const PatchVerdict();

  factory PatchVerdict.fromJson(Object? input) {
    if (input is! Map<String, Object?>) {
      throw const ContractException(ContractError.invalidShape);
    }
    switch (input['verdict']) {
      case 'patch':
        final json = objectFields(input, {'verdict', 'patch'});
        return PatchAvailable(ReloadPatch.fromJson(json['patch']));
      case 'restart-required':
        final json = objectFields(input, {'verdict', 'causes'});
        final causes = json['causes'];
        if (causes is! List<Object?> ||
            causes.isEmpty ||
            causes.length > ProtocolLimits.maxRestartCauses) {
          throw const ContractException(ContractError.limitExceeded);
        }
        return RestartRequired([
          for (final cause in causes) RestartCause.fromJson(cause),
        ]);
      case 'unchanged':
        final hasTarget = input.containsKey('target');
        final json = objectFields(input, {'verdict', if (hasTarget) 'target'});
        return PatchUnchanged(
          hasTarget
              ? stringField(json['target'], RegExp(r'^[a-f0-9]{64}$'))
              : null,
        );
      default:
        throw const ContractException(ContractError.invalidValue);
    }
  }

  Map<String, Object?> toJson();
}

final class PatchAvailable extends PatchVerdict {
  const PatchAvailable(this.patch);
  final ReloadPatch patch;
  @override
  Map<String, Object?> toJson() => {
    'verdict': 'patch',
    'patch': patch.toJson(),
  };
}

final class RestartRequired extends PatchVerdict {
  RestartRequired(Iterable<RestartCause> causes)
    : causes = List.unmodifiable(causes.toList());
  final List<RestartCause> causes;
  @override
  Map<String, Object?> toJson() => {
    'verdict': 'restart-required',
    'causes': [for (final cause in causes) cause.toJson()],
  };
}

/// The save changed nothing the running code depends on, such as a comment.
final class PatchUnchanged extends PatchVerdict {
  const PatchUnchanged([this.target]);

  /// The build the runner is then current with, when the server says.
  final String? target;
  @override
  Map<String, Object?> toJson() => {
    'verdict': 'unchanged',
    if (target != null) 'target': target,
  };
}
