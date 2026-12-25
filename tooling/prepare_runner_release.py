import argparse
import hashlib
import json
import plistlib
import re
import shutil
import subprocess
import sys
from pathlib import Path
from urllib.parse import urlparse
from urllib.request import url2pathname

from common import ROOT, digest, run
from host_sources import prepare

PHONE = ROOT / 'tooling/release_runtime/iphone'
RUNNER = ROOT / 'tooling/release_runtime/runner'

# A general-body patch is written in a helper library, and the runner's engine looks it up by
# name. The compiler must use the name the runner's engine was built with. The iOS runner
# submitted to the App Store was built before the rename and still looks for fluttergo_patch;
# every later runner looks for zapbird_patch, which is what the template says.
TEMPLATE_PATCH_LIBRARY = 'zapbird_patch'
PATCH_LIBRARY = TEMPLATE_PATCH_LIBRARY


def patch_library_source():
    """The patch library program with the helper library named as the runner's engine expects."""
    text = (RUNNER / 'patch_library.dart.template').read_bytes()
    marker = f'package:{TEMPLATE_PATCH_LIBRARY}/patch.dart'.encode()
    if marker not in text:
        raise ValueError('The patch library template does not name its helper library')
    return text.replace(marker, f'package:{PATCH_LIBRARY}/patch.dart'.encode())
VALIDATOR_SOURCE = '''
import 'dart:convert';
import 'dart:io';
import 'package:dynamic_modules/dynamic_modules.dart';

// Loads the modules named on the command line, in order: the module the runner
// runs, then any patch. After each it says LOADED. It then loads one more module
// for every path line it is sent, until its input ends. A module the VM cannot
// load takes this process down, which is what it is for.
Future<void> main(List<String> arguments) async {
  for (final path in arguments) {
    patchLoadModule(File(path).readAsBytesSync());
  }
  stdout.writeln('LOADED');
  await stdout.flush();
  await for (final line in stdin
      .transform(utf8.decoder)
      .transform(const LineSplitter())) {
    if (line.trim().isEmpty) continue;
    patchLoadModule(File(line.trim()).readAsBytesSync());
    stdout.writeln('LOADED');
    await stdout.flush();
  }
  exit(0);
}
'''
sys.path.insert(0, str(PHONE))
import bundled_packages  # noqa: E402


def tool(tools, name):
    """A tool of the Dart build; Windows builds name them with .exe."""
    plain = tools / name
    windows = tools / (name + '.exe')
    return windows if windows.is_file() and not plain.is_file() else plain


def compile_host(runtime, compiler, common, interface, source, output, name, mode, log):
    run([runtime, '--disable-dart-dev', compiler, *common, f'--{mode}', '--no-embed-sources',
         '--dynamic-interface', interface.as_uri(), '--output', output / name, source.as_uri()],
        output, output / log, timeout=900)


def ios_assets(flutter, assets, artifacts, output):
    """The runner's assets and native assets, built the way Xcode would build them.

    The Flutter tool's own iOS bundle step provides the asset folder, the shaders
    and the native-assets manifest, and builds the frameworks for packages with
    build hooks (path_provider's `objective_c`). Only the assets and those
    frameworks are used. The tool's compiled app and engine are discarded, since
    the app embeds the host and engine prepared here instead.
    """
    runner = ROOT / 'apps/runner'
    bundle = output / 'ios_bundle'
    sdk = subprocess.check_output(['xcrun', '--sdk', 'iphoneos', '--show-sdk-path'], text=True).strip()
    run([flutter / 'bin/flutter', 'assemble', '--no-version-check', '--output', bundle,
         '-dTargetPlatform=ios', '-dBuildMode=release', '-dIosArchs=arm64', f'-dSdkRoot={sdk}',
         '-dTargetFile=lib/main.dart', '-dMinIosVersion=15.0', '-dDartObfuscation=false',
         '-dTreeShakeIcons=false', 'release_ios_bundle_flutter_assets'],
        runner, output / 'assets.log', timeout=1200)
    source = bundle / 'App.framework/flutter_assets'
    hashes = {}
    for file in sorted(source.rglob('*')):
        if file.is_symlink():
            raise ValueError('Asset bundle contains a link')
        if not file.is_file():
            continue
        if file.name == 'kernel_blob.bin' or file.suffix in ['.dill', '.bytecode', '.snapshot']:
            raise ValueError('Asset bundle contains compiled app code')
        relative = file.relative_to(source)
        (assets / relative).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(file, assets / relative)
        hashes[str(relative)] = digest(assets / relative)
    natives = artifacts / 'NativeAssets'
    natives.mkdir()
    for framework in sorted((runner / 'build/native_assets/ios').glob('*.framework')):
        shutil.copytree(framework, natives / framework.name, symlinks=True)
    return hashes


def build_module_compiler(tools, output):
    """The SDK's bytecode compiler with a module id, so each edit of a project can be loaded.

    The VM will not load a library whose URI is already loaded, and every compile of a
    project defines the same libraries. The compiler built here marks each module's
    libraries with an id. It is built from the pinned SDK sources with the pinned tools.
    """
    sdk = tools.parents[1]
    packages = sdk / '.dart_tool/package_config.json'
    template = RUNNER / 'dart2bytecode_modules.dart.template'
    # The compiler is a template so this repository's analysis does not try to resolve the
    # SDK's internal packages. It is compiled from a copy with the usual extension.
    source = output / 'dart2bytecode_modules.dart'
    source.write_bytes(template.read_bytes())
    shared = patch_library_source()
    (output / 'patch_library.dart').write_bytes(shared)
    if not packages.is_file():
        raise ValueError('The Dart SDK checkout has no package configuration')
    dill, snapshot = output / 'dart2bytecode_modules.dill', output / 'dart2bytecode_modules.snapshot'
    run([tool(tools, 'dartaotruntime_product'), '--disable-dart-dev', tools / 'gen/gen_kernel_aot.dart.snapshot',
         '--packages', packages, '--platform', tools / 'vm_platform.dill', '--aot', '--target=vm',
         '-Ddart.vm.product=true', '--output', dill, source], output, output / 'module-compiler.log',
        timeout=900)
    run([tool(tools, 'gen_snapshot_product'), '--snapshot-kind=app-aot-elf', f'--elf={snapshot}', dill],
        output, output / 'module-compiler-snapshot.log', timeout=900)
    dill.unlink()
    return snapshot, hashlib.sha256(template.read_bytes() + shared).hexdigest()


# The resident compiler recompiles only the files that changed. The front end's
# dynamic module validator judges every class it cannot find among the libraries
# of the current round to be host code, which would reject a project's own classes
# in the libraries that were not rebuilt. This one change lets the compiler tell it
# which libraries belong to the module. It is applied to a copy of the front end
# that only the resident compiler is built from.
VALIDATOR = 'src/kernel/dynamic_module_validator.dart'
VALIDATOR_HOOK = """/// Libraries of the module that were built before and are not rebuilt in this
/// round. A compiler that rebuilds only what changed sets this, so that the
/// validator does not take the module's other libraries for host code.
Iterable<Library> Function()? knownModuleLibraries;

/// Validate dynamic module [libraries]."""


def patched_front_end(sdk, output):
    """A copy of the SDK's front end with the validator hook, and a package
    configuration that uses it. Returns the configuration and a hash of the change."""
    source = sdk / 'pkg/front_end/lib'
    target = output / 'patched/front_end/lib'
    if target.parent.parent.exists():
        shutil.rmtree(target.parent.parent)
    shutil.copytree(source, target, symlinks=False)
    path = target / VALIDATOR
    text = path.read_text()
    old_call = 'new Set.of(libraries),'
    old_doc = '/// Validate dynamic module [libraries].'
    if text.count(old_call) != 1 or text.count(old_doc) != 1:
        raise ValueError('The Dart SDK front end changed: the validator patch no longer applies')
    text = text.replace(old_call, 'new Set.of(libraries)..addAll(knownModuleLibraries?.call() ?? const []),')
    text = text.replace(old_doc, VALIDATOR_HOOK)
    path.write_text(text)
    packages = json.loads((sdk / '.dart_tool/package_config.json').read_text())
    base = (sdk / '.dart_tool').resolve()
    for package in packages['packages']:
        root = package['rootUri']
        absolute = (Path(url2pathname(urlparse(root).path)) if root.startswith('file://')
                    else (base / root).resolve())
        package['rootUri'] = absolute.as_uri()
        if package['name'] == 'front_end':
            package['rootUri'] = (output / 'patched/front_end').resolve().as_uri()
    config = output / 'patched/package_config.json'
    config.write_text(json.dumps(packages))
    return config, hashlib.sha256((VALIDATOR_HOOK + old_call).encode()).hexdigest()


def build_resident_compiler(tools, output):
    """The bytecode compiler that stays running between saves.

    It keeps the front end's state and loads the platform and the host once, so a
    save costs the files that changed. Its output is the same as the module compiler's
    for the same sources, which a test in the server compares.
    """
    sdk = tools.parents[1]
    template = RUNNER / 'dart2bytecode_resident.dart.template'
    source = output / 'dart2bytecode_resident.dart'
    source.write_bytes(template.read_bytes())
    shared = patch_library_source()
    (output / 'patch_library.dart').write_bytes(shared)
    packages, patch_hash = patched_front_end(sdk, output)
    dill, snapshot = output / 'dart2bytecode_resident.dill', output / 'dart2bytecode_resident.snapshot'
    run([tool(tools, 'dartaotruntime_product'), '--disable-dart-dev', tools / 'gen/gen_kernel_aot.dart.snapshot',
         '--packages', packages, '--platform', tools / 'vm_platform.dill', '--aot', '--target=vm',
         '-Ddart.vm.product=true', '--output', dill, source], output, output / 'resident-compiler.log',
        timeout=900)
    run([tool(tools, 'gen_snapshot_product'), '--snapshot-kind=app-aot-elf', f'--elf={snapshot}', dill],
        output, output / 'resident-compiler-snapshot.log', timeout=900)
    dill.unlink()
    return snapshot, hashlib.sha256(
        template.read_bytes() + shared + patch_hash.encode()).hexdigest()


def android_assets(flutter, assets, output):
    """The runner's assets, built by the Flutter tool's asset step alone.

    The tool's compiled app and engine are not used. The app embeds the host and engine
    prepared here instead.
    """
    runner = ROOT / 'apps/runner'
    bundle = output / 'android_bundle'
    # A release bundle copies the assets and compiles nothing (the release bundle target is
    # assets only). The assemble target copy_assets writes outside its output folder, so it
    # cannot be used here.
    run([flutter / 'bin/flutter', 'build', 'bundle', '--release', '--no-pub',
         '--target-platform', 'android-arm64', '--asset-dir', bundle / 'flutter_assets'],
        runner, output / 'assets.log', timeout=1200)
    # The asset step may put the files in flutter_assets or straight in the output folder,
    # so the folder is found by the asset manifest that every bundle has.
    manifest = next(iter(sorted(bundle.rglob('AssetManifest.bin'))), None)
    if manifest is None:
        listing = sorted(str(p.relative_to(bundle)) for p in bundle.rglob('*'))[:40]
        raise ValueError('The asset step produced no AssetManifest.bin. It made: ' + ', '.join(listing))
    source = manifest.parent
    assets.mkdir(parents=True, exist_ok=True)
    hashes = {}
    for file in sorted(source.rglob('*')):
        if file.is_symlink():
            raise ValueError('Asset bundle contains a link')
        if not file.is_file():
            continue
        if file.name == 'kernel_blob.bin' or file.suffix in ['.dill', '.bytecode', '.snapshot']:
            raise ValueError('Asset bundle contains compiled app code')
        relative = file.relative_to(source)
        (assets / relative).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(file, assets / relative)
        hashes[str(relative)] = digest(assets / relative)
    return hashes


def find_gen_snapshot(engine, target):
    if target == 'ios':
        found = list(engine.glob('clang_*/gen_snapshot_arm64'))
        message = 'Build the iOS create_arm_gen_snapshot target first'
    else:
        found = [p for p in [*engine.glob('clang_*/gen_snapshot'), engine / 'gen_snapshot'] if p.is_file()]
        message = 'The Android engine build has no gen_snapshot for arm64'
    if len(found) != 1:
        raise ValueError(message)
    return found[0]


def build_module_check(tools, engine, imports, interface, common, output, report):
    """The program the computer runs to try a patch module before offering it.

    A module the VM cannot load aborts the process that loads it, so it is loaded
    first in a throwaway engine on the computer: the running module, then the patch.
    The check is a small native host and an app compiled against the same
    interface as the runner. It needs a macOS engine built with the method patch
    channel.
    """
    check = output / 'module-check'
    prebuilt = engine / 'module-check'
    if not prebuilt.is_file():
        raise ValueError('The validator engine has no module-check. It comes with the engine bundle.')
    shutil.copy2(prebuilt, check)
    library = engine / 'FlutterEmbedder.framework/FlutterEmbedder'
    icu = engine / 'FlutterEmbedder.framework/Resources/icudtl.dat'
    for needed in (library, icu):
        if not needed.is_file():
            raise ValueError(f'The validator engine has no {needed.name}')
    arguments = (engine / 'args.gn').read_text()
    if 'dart_dynamic_modules = true' not in arguments or 'target_os = "mac"' not in arguments:
        raise ValueError('The validator engine must be a macOS build with dynamic modules')
    program = output / 'sources/validate_module.dart'
    program.write_text(imports + VALIDATOR_SOURCE)
    runtime = tools / 'dartaotruntime_product'
    compile_host(runtime, tools / 'gen/gen_kernel_aot.dart.snapshot', common, interface, program, output,
                 'validate-module.dill', 'aot', 'validate-module.log')
    snapshot = output / 'validate_module.snapshot'
    run([tool(tools, 'gen_snapshot_product'), '--snapshot-kind=app-aot-elf', f'--elf={snapshot}',
         output / 'validate-module.dill'], output, output / 'validate-module-snapshot.log', timeout=1200)
    report['moduleValidator'] = {'host': str(check), 'engine': str(library), 'icu': str(icu),
                                 'snapshot': str(snapshot), 'assets': str(output)}
    for path in (check, library, icu, snapshot):
        report['compilerArtifacts'][str(path)] = digest(path)


def prepare_runner(source, tools, engine, flutter, output, report, stage, target='ios',
                   validator_engine=None):
    sources = prepare(source, output, report)
    report['targetPlatform'] = target
    platform = engine / 'flutter_patched_sdk/platform_strong.dill'
    arguments = (engine / 'args.gn').read_text()
    for flag in ['dart_dynamic_modules = true', 'flutter_runtime_mode = "release"',
                 f'target_os = "{target}"', 'target_cpu = "arm64"']:
        if flag not in arguments:
            raise ValueError(f'Unexpected engine configuration: {flag}')
    runtime = tools / 'dartaotruntime_product'
    compiler = tools / 'gen/gen_kernel_aot.dart.snapshot'
    bytecode = tools / 'gen/dart2bytecode.dart.snapshot'
    snapshot = find_gen_snapshot(engine, target)
    report['compilerArtifacts'] = {str(p): digest(p) for p in
                                   [runtime, compiler, bytecode, snapshot, platform, engine / 'args.gn']}
    report['applicationCompatibilityProfile'] = True
    module_compiler, module_source = build_module_compiler(tools, output)
    report['moduleCompiler'] = str(module_compiler)
    report['moduleCompilerSourceHash'] = module_source
    report['compilerArtifacts'][str(module_compiler)] = digest(module_compiler)
    resident, resident_source = build_resident_compiler(tools, output)
    report['residentCompiler'] = str(resident)
    report['patchFieldValues'] = True
    report['residentCompilerSourceHash'] = resident_source
    report['compilerArtifacts'][str(resident)] = digest(resident)
    config = output / 'packages.json'
    common = ['--target', 'flutter', '--packages', config,
              '-Ddart.vm.profile=false', '-Ddart.vm.product=true', '--platform', platform]

    # The catalog host has only the bundled packages. Scanning it finds the
    # packages bundling pulls in, without the runner's own dependencies.
    imports = ((PHONE / 'application_imports.dart.template').read_text()
               + bundled_packages.host_imports(config) + '\n')
    base = (PHONE / 'application_interface.yaml').read_text()
    interface = sources / 'dynamic_interface.yaml'
    interface.write_text(bundled_packages.extend_interface(base, config))
    (sources / 'catalog_host.dart').write_text(imports + 'void main() {}\n')
    compile_host(runtime, compiler, common, interface, sources / 'catalog_host.dart', output,
                 'host-scan.dill', 'no-aot', 'host-scan.log')
    extra = bundled_packages.transitive_libraries(output / 'host-scan.dill', config,
                                                  set(bundled_packages.names()))
    (output / 'host-scan.dill').unlink()
    interface.write_text(bundled_packages.extend_interface(base, config, extra))
    report['bundledPackages'] = bundled_packages.report(config)
    report['transitiveLibraries'] = extra
    report['dynamicInterfaceHash'] = digest(interface)

    # The Flutter tool registers the Dart side of plugins from a file it generates
    # when it builds an app. The host is compiled another way, so the same
    # registrations are generated here from the runner's own dependencies.
    run(['dart', 'run', 'packages/zapbird_server/tool/runner_plugins.dart', '--check'],
        ROOT, output / 'plugin-inventory.log')
    run(['dart', 'run', 'packages/zapbird_server/tool/runner_plugins.dart',
         '--registrant', sources / 'runner_plugins.dart', '--platform', target],
        ROOT, output / 'plugin-registrant.log')
    inventory = (ROOT / 'apps/runner/lib/kernel/bundled_plugins.dart').read_text()
    report['nativePlugins'] = json.loads(re.search(r"r'''(.*)'''", inventory, re.S).group(1))
    report['pluginRegistrantHash'] = digest(sources / 'runner_plugins.dart')

    # The runner itself is the host.
    shutil.copy2(RUNNER / 'native_patch_channel.dart.template', sources / 'native_patch_channel.dart')
    (sources / 'host.dart').write_text(imports + (RUNNER / 'runner_host.dart.template').read_text())
    for mode in ['aot', 'no-aot']:
        compile_host(runtime, compiler, common, interface, sources / 'host.dart', output,
                     f'host-{mode}.dill', mode, f'host-{mode}.log')
    report['hostImportHash'] = digest(output / 'host-no-aot.dill')
    report['hostDigest'] = hashlib.sha256(
        f"{report['hostImportHash']}:{report['dynamicInterfaceHash']}".encode()).hexdigest()
    if validator_engine is not None:
        build_module_check(tools, validator_engine, imports, interface, common, output, report)
    report['status'] = 'Host compiled; app not assembled'
    if stage == 'host':
        return
    artifacts = output / 'artifacts'
    if artifacts.exists():
        shutil.rmtree(artifacts)
    if target == 'android':
        assemble_android(snapshot, engine, flutter, output, artifacts, report)
        return
    app = artifacts / 'App.framework'
    app.mkdir(parents=True)
    assembly = output / 'snapshot.S'
    run([snapshot, '--snapshot-kind=app-aot-assembly', f'--assembly={assembly}',
         output / 'host-aot.dill'], output, output / 'snapshot.log', timeout=1200)
    sdk = subprocess.check_output(['xcrun', '--sdk', 'iphoneos', '--show-sdk-path'], text=True).strip()
    run(['xcrun', '--sdk', 'iphoneos', 'clang', '-target', 'arm64-apple-ios15.0', '-isysroot', sdk,
         '-dynamiclib', '-Wl,-install_name,@rpath/App.framework/App', assembly, '-o', app / 'App'],
        output, output / 'link.log')
    info = dict(CFBundleExecutable='App', CFBundleIdentifier='dev.zapbird.runner.App',
                CFBundleName='App', CFBundlePackageType='FMWK', CFBundleVersion='1',
                CFBundleShortVersionString='0.1.0', MinimumOSVersion='15.0',
                CFBundleInfoDictionaryVersion='6.0', CFBundleDevelopmentRegion='en',
                CFBundleSupportedPlatforms=['iPhoneOS'])
    (app / 'Info.plist').write_bytes(plistlib.dumps(info))
    assets = app / 'flutter_assets'
    report['bundledAssets'] = ios_assets(flutter, assets, artifacts, output)
    (assets / 'zapbird_host.json').write_text(json.dumps({'host': report['hostDigest']}) + '\n')
    report['bundledAssets']['zapbird_host.json'] = digest(assets / 'zapbird_host.json')
    framework = engine / 'Flutter.framework'
    shutil.copytree(framework, artifacts / 'Flutter.framework', symlinks=True)
    report.update(hostHash=digest(app / 'App'), engineHash=digest(framework / 'Flutter'),
                  deviceTested=False, status='Prepared; unsigned iPhone build and device execution pending')


def assemble_android(snapshot, engine, flutter, output, artifacts, report):
    """libapp.so is the compiled host; libflutter.so is the custom engine's."""
    library = artifacts / 'arm64-v8a/libapp.so'
    library.parent.mkdir(parents=True)
    run([snapshot, '--snapshot-kind=app-aot-elf', f'--elf={library}', output / 'host-aot.dill'],
        output, output / 'snapshot.log', timeout=1200)
    jar = engine / 'lib.stripped/libflutter.so'
    if not jar.is_file():
        jar = engine / 'libflutter.so'
    if not jar.is_file():
        raise ValueError('The Android engine build has no libflutter.so')
    shutil.copy2(jar, artifacts / 'arm64-v8a/libflutter.so')
    assets = artifacts / 'flutter_assets'
    report['bundledAssets'] = android_assets(flutter, assets, output)
    (assets / 'zapbird_host.json').write_text(json.dumps({'host': report['hostDigest']}) + '\n')
    report['bundledAssets']['zapbird_host.json'] = digest(assets / 'zapbird_host.json')
    report.update(hostHash=digest(library), engineHash=digest(jar), deviceTested=False,
                  status='Prepared; Android build and device execution pending')


def main():
    parser = argparse.ArgumentParser(description='Compile the runner as an AOT host with the '
                                     'dynamic interface, and assemble its iOS frameworks.')
    for name in ['flutter-source', 'dart-build', 'engine-build', 'installed-flutter', 'output']:
        parser.add_argument('--' + name, type=Path, required=True)
    parser.add_argument('--stage', choices=['host', 'app'], default='app',
                        help='host stops after the host is compiled, which is enough to compile projects')
    parser.add_argument('--platform', choices=['ios', 'android'], default='ios')
    parser.add_argument('--patch-library', default=TEMPLATE_PATCH_LIBRARY,
                        help='the name of the patch helper library the runner engine looks up')
    parser.add_argument('--validator-engine', type=Path,
                        help='a macOS engine build with the method patch channel; without it the '
                             'computer never offers in-place patches')
    args = parser.parse_args()
    global PATCH_LIBRARY
    PATCH_LIBRARY = args.patch_library
    source, tools, engine, flutter, output = [p.resolve() for p in [
        args.flutter_source, args.dart_build, args.engine_build, args.installed_flutter, args.output]]
    for protected in [ROOT, source, tools, engine, flutter]:
        if output.is_relative_to(protected) or protected.is_relative_to(output):
            parser.error('Keep the output separate from source and installed SDK folders')
    if output.exists() and any(output.iterdir()):
        parser.error('Choose a new output folder; existing builds are preserved')
    output.mkdir(parents=True, exist_ok=True)
    report = {'status': 'not prepared', 'deviceTested': False,
              'paths': {'flutterSource': str(source), 'dartBuild': str(tools), 'engineBuild': str(engine),
                        'installedFlutter': str(flutter), 'output': str(output)}}
    try:
        prepare_runner(source, tools, engine, flutter, output, report, args.stage, args.platform,
                       args.validator_engine.resolve() if args.validator_engine else None)
    except (OSError, ValueError, RuntimeError, subprocess.TimeoutExpired) as error:
        report.update(status='blocked', error=str(error))
    (output / 'report.json').write_text(json.dumps(report, indent=2) + '\n')
    print(report['status'])
    if 'error' in report:
        print(report['error'])
    return 1 if report['status'] == 'blocked' else 0


if __name__ == '__main__':
    raise SystemExit(main())
