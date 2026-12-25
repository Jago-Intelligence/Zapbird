import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:zapbird_server/zapbird_server.dart';

String hashOf(List<int> bytes) => sha256.convert(bytes).toString();

/// A host folder with the files and hashes a prepared host has, but small.
Future<Directory> hostFixture({
  Map<String, String> bundled = const {'get': '4.7.3', 'provider': '6.1.5+1'},
  List<String> transitive = const ['package:nested/nested.dart'],
  Set<String> native = const {'provider'},
  Map<String, String> iosPlugins = const {'camera_avfoundation': '0.10.3'},
  Map<String, String> androidPlugins = const {},
  bool compatibility = true,
  bool resident = true,
  String? targetPlatform,
  List<Map<String, Object?>> packageEntries = const [],
  bool moduleCheck = false,
}) async {
  final directory = await Directory.systemTemp.createTemp('zapbird_host_');
  Directory('${directory.path}/dart').createSync(recursive: true);
  final engine = Directory('${directory.path}/engine/flutter_patched_sdk')
    ..createSync(recursive: true);
  Future<String> write(String path, String content) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsString(content);
    return hashOf(utf8.encode(content));
  }

  final runtimePath = '${directory.path}/dart/dartaotruntime_product';
  final snapshotPath = '${directory.path}/dart2bytecode_modules.snapshot';
  final residentPath = '${directory.path}/dart2bytecode_resident.snapshot';
  final platformPath = '${engine.path}/platform_strong.dill';
  final artifacts = {
    if (resident) residentPath: await write(residentPath, 'resident'),
    runtimePath: await write(runtimePath, 'runtime'),
    snapshotPath: await write(snapshotPath, 'snapshot'),
    platformPath: await write(platformPath, 'platform'),
  };
  final checkFiles = {
    'host': '${directory.path}/validator/module-check',
    'engine': '${directory.path}/validator/FlutterEmbedder',
    'icu': '${directory.path}/validator/icudtl.dat',
    'snapshot': '${directory.path}/validator/validate_module.snapshot',
  };
  if (moduleCheck) {
    for (final path in checkFiles.values) {
      artifacts[path] = await write(path, 'check ${path.split('/').last}');
    }
    Directory('${directory.path}/validator/assets').createSync(recursive: true);
  }
  final report = {
    if (moduleCheck)
      'moduleValidator': {
        ...checkFiles,
        'assets': '${directory.path}/validator/assets',
      },
    'applicationCompatibilityProfile': compatibility,
    'paths': {
      'dartBuild': '${directory.path}/dart',
      'engineBuild': '${directory.path}/engine',
    },
    'moduleCompiler': snapshotPath,
    if (resident) 'residentCompiler': residentPath,
    if (targetPlatform != null) 'targetPlatform': targetPlatform,
    'compilerArtifacts': artifacts,
    'hostImportHash': await write('${directory.path}/host-no-aot.dill', 'host'),
    'dynamicInterfaceHash': await write(
      '${directory.path}/sources/dynamic_interface.yaml',
      'callable: []',
    ),
    'packageConfigHash': await write(
      '${directory.path}/packages.json',
      jsonEncode({'configVersion': 2, 'packages': packageEntries}),
    ),
    'bundledPackages': {
      for (final entry in bundled.entries)
        entry.key: {
          'kind': native.contains(entry.key) ? 'native' : 'dart',
          'version': entry.value,
        },
    },
    'nativePlugins': {
      'schemaVersion': 1,
      'platforms': {'ios': iosPlugins, 'android': androidPlugins},
    },
    'transitiveLibraries': transitive,
  };
  await File('${directory.path}/report.json').writeAsString(jsonEncode(report));
  return directory;
}

/// Returns canned bytecode, or fails, and counts how often it was asked.
final class FakeBytecodeCompiler implements BytecodeCompiler {
  int compiles = 0;
  Object? failure;
  Uint8List output = Uint8List.fromList([1, 2, 3]);
  final projects = <String>[];
  final modules = <String>[];
  final defines = <Map<String, String>>[];
  final changed = <List<String>>[];

  int restarts = 0;

  /// Makes the bytes carry the module name, as real bytecode does.
  bool moduleInOutput = false;

  @override
  Future<void> restart() async => restarts++;

  /// What [compilePatch] returns, or throws when set.
  Uint8List patchOutput = Uint8List.fromList([7, 7, 7]);
  Object? patchFailure;
  final patches =
      <({String module, String root, List<Map<String, String>> members})>[];

  @override
  Future<Uint8List> compilePatch({
    required Directory project,
    required String package,
    required Directory work,
    required String module,
    required String rootModule,
    required List<Map<String, String>> members,
    Map<String, String> defines = const {},
  }) async {
    patches.add((module: module, root: rootModule, members: members));
    final failure = patchFailure;
    if (failure != null) throw failure;
    return patchOutput;
  }

  /// Whether [compileWithPatch] makes the patch along with the module.
  bool patchWithBuild = true;
  final withBuild =
      <
        ({
          String module,
          String root,
          String patchModule,
          List<Map<String, String>> members,
        })
      >[];

  @override
  Future<CompiledWithPatch> compileWithPatch({
    required Directory project,
    required String package,
    required Directory work,
    required String module,
    required String patchRoot,
    required String patchModule,
    required List<Map<String, String>> patchMembers,
    Map<String, String> defines = const {},
    List<String> changed = const [],
  }) async {
    final bytes = await compile(
      project: project,
      package: package,
      work: work,
      module: module,
      defines: defines,
      changed: changed,
    );
    withBuild.add((
      module: module,
      root: patchRoot,
      patchModule: patchModule,
      members: patchMembers,
    ));
    return patchWithBuild
        ? CompiledWithPatch(bytes, patchOutput, null)
        : CompiledWithPatch(bytes, null, 'not made');
  }

  @override
  Future<void> close() async {}

  @override
  Future<Uint8List> compile({
    required Directory project,
    required String package,
    required Directory work,
    required String module,
    Map<String, String> defines = const {},
    List<String> changed = const [],
  }) async {
    compiles++;
    this.changed.add(changed);
    this.defines.add(defines);
    projects.add(package);
    modules.add(module);
    final error = failure;
    if (error != null) throw error;
    if (moduleInOutput) {
      return Uint8List.fromList([...output, ...utf8.encode(module)]);
    }
    return output;
  }
}

/// Builds assets from a fixed set of files and counts how often it is asked.
final class FakeAssetBuilder implements ProjectAssetBuilder {
  FakeAssetBuilder([Map<String, String>? files])
    : files = files ?? {'assets/backend.json': '{"mode":"demo"}'};
  Map<String, String> files;
  Object? failure;
  int builds = 0;

  /// The folders it has made, in order.
  final created = <Directory>[];

  /// Runs during a build, like the Flutter tool touching the project.
  Future<void> Function(Directory project)? onBuild;

  @override
  Future<ProjectAssets> build(Directory project, Directory work) async {
    builds++;
    await onBuild?.call(project);
    final error = failure;
    if (error != null) throw error;
    final output = await work.createTemp('assets_');
    created.add(output);
    for (final entry in files.entries) {
      final file = File('${output.path}/${entry.key}');
      await file.parent.create(recursive: true);
      await file.writeAsString(entry.value);
    }
    // What the Flutter tool also writes, and the bundle should not carry.
    await File('${output.path}/.last_build_id').writeAsString('x');
    await File('${output.path}/NOTICES.Z').writeAsString('n');
    await Directory('${output.path}/shaders').create();
    await File('${output.path}/shaders/a.frag').writeAsString('s');
    return ProjectAssets.describe(output);
  }
}
