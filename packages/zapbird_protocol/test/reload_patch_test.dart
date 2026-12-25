import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

Map<String, Object?> member({String name = 'build'}) => {
  'library': 'package:app/main.dart',
  'owner': 'Home',
  'name': name,
  'kind': 'method',
  'signature': 'a' * 64,
  'body': 'b' * 64,
  'features': ['general-body'],
};

Map<String, Object?> patch({List<Object?>? members}) => {
  'schemaVersion': 1,
  'base': 'c' * 64,
  'target': 'd' * 64,
  'baseModule': 'm1',
  'targetModule': 'm2',
  'members': members ?? [member()],
};

void main() {
  final rejects = throwsA(isA<ContractException>());

  test('a patch round-trips', () {
    final input = patch();
    expect(ReloadPatch.fromJson(input).toJson(), input);
  });

  test('verdicts round-trip', () {
    for (final json in <Map<String, Object?>>[
      {'verdict': 'patch', 'patch': patch()},
      {
        'verdict': 'restart-required',
        'causes': [
          {'reason': 'members', 'where': 'Home'},
        ],
      },
      {'verdict': 'unchanged'},
    ]) {
      expect(PatchVerdict.fromJson(json).toJson(), json);
    }
  });

  group('is rejected', () {
    final bad = <String, Map<String, Object?>>{
      'no members': patch(members: []),
      'same base and target': {...patch(), 'target': 'c' * 64},
      'duplicate member': patch(members: [member(), member()]),
      'unknown feature': patch(
        members: [
          {
            ...member(),
            'features': ['x'],
          },
        ],
      ),
      'bad digest': {...patch(), 'base': 'nothex'},
      'bad module': {...patch(), 'targetModule': '../x'},
      'extra field': {...patch(), 'extra': 1},
      'wrong version': {...patch(), 'schemaVersion': 2},
      'bad identifier': patch(members: [member(name: 'a b')]),
      'too many': patch(
        members: [
          for (var i = 0; i < ProtocolLimits.maxPatchMembers + 1; i++)
            member(name: 'm$i'),
        ],
      ),
    };
    bad.forEach(
      (name, json) => test(name, () {
        expect(() => ReloadPatch.fromJson(json), rejects);
      }),
    );
  });

  test('unknown verdicts and reasons are rejected', () {
    expect(() => PatchVerdict.fromJson({'verdict': 'maybe'}), rejects);
    expect(
      () => PatchVerdict.fromJson({
        'verdict': 'restart-required',
        'causes': [
          {'reason': 'because', 'where': 'x'},
        ],
      }),
      rejects,
    );
    expect(
      () => PatchVerdict.fromJson({
        'verdict': 'restart-required',
        'causes': <Object?>[],
      }),
      rejects,
    );
  });

  test('a patch can name the module to download', () {
    final input = {...patch(), 'module': 'e' * 64, 'size': 1234};
    final parsed = ReloadPatch.fromJson(input);
    expect(parsed.module, 'e' * 64);
    expect(parsed.size, 1234);
    expect(parsed.toJson(), input);
    expect(ReloadPatch.fromJson(patch()).module, isNull);
    expect(
      () => ReloadPatch.fromJson({...patch(), 'module': 'e' * 64}),
      rejects,
    );
    expect(
      () => ReloadPatch.fromJson({...patch(), 'module': 'x', 'size': 1}),
      rejects,
    );
    expect(
      () => ReloadPatch.fromJson({...patch(), 'module': 'e' * 64, 'size': 0}),
      rejects,
    );
  });

  test('an unchanged verdict can name the build it leaves the phone at', () {
    final json = {'verdict': 'unchanged', 'target': 'f' * 64};
    final verdict = PatchVerdict.fromJson(json) as PatchUnchanged;
    expect(verdict.target, 'f' * 64);
    expect(verdict.toJson(), json);
    expect(
      (PatchVerdict.fromJson({'verdict': 'unchanged'}) as PatchUnchanged)
          .target,
      isNull,
    );
  });
}
