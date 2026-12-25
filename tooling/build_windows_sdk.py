#!/usr/bin/env python3
"""Makes the Windows (x64) runner SDK from an SDK that was packed on a Mac.

Most of an SDK is the same on every computer: the host description, the platform
dill, the interface and the library sources. Only the Dart runtime and the two
bytecode compilers are native code. This keeps everything from the Mac SDK and
replaces those three with ones built here, from the same pinned Dart revision, so
the runner build (the host digest) stays the same and the phone's runner works
with it unchanged.

Run it on Windows, with Python 3.9+:

  python tooling\\build_windows_sdk.py ^
    --base-sdk zapbird-sdk-0.4.0-c40ca0fdcb55.tar.gz ^
    --engine-bundle C:\\engine-bundle ^
    --output C:\\zapbird-windows --version 0.4.0

--engine-bundle is the Windows engine bundle: the Dart tools and the patched engine,
built from the pinned revisions outside this repository and published as one archive
with its checksum. It holds manifest.json (with the Dart revision it was built from,
which must be the one the Mac SDK was built from), tools\\ (dartaotruntime_product.exe,
gen_snapshot_product.exe, vm_platform.dill and gen\\gen_kernel_aot.dart.snapshot) and
engine\\ (flutter_engine.dll, icudtl.dat, gen_snapshot.exe, args.gn and module-check.exe).

Keeping the app running on a save needs the module check: a throwaway engine on
this computer that loads every patch before the phone gets it. Without the engine
folder the SDK has no module check: everything works, and every save is a full reload.
"""
import argparse
import json
import shutil
import subprocess
import sys
import tarfile
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import prepare_runner_release  # noqa: E402
from package_runner_sdk import sha256  # noqa: E402
from prepare_runner_release import (  # noqa: E402
    build_module_compiler, build_resident_compiler, compile_host, tool)
from common import ROOT, run  # noqa: E402

COMPUTER = 'windows-x64'


def unpack(base, work):
    """The Mac SDK as a folder: the folder itself, or a .tar.gz of it."""
    if base.is_dir():
        return base
    folder = work / 'base'
    folder.mkdir()
    with tarfile.open(base) as tar:
        for member in tar.getmembers():
            parts = Path(member.name).parts
            if member.name.startswith('/') or '..' in parts or not (member.isfile() or member.isdir()):
                raise SystemExit(f'The archive has an entry that should not be there: {member.name}')
        tar.extractall(folder)
    inside = [p for p in folder.iterdir() if p.is_dir()]
    if len(inside) != 1:
        raise SystemExit('The archive should hold exactly one SDK folder.')
    return inside[0]


def skip_mac_files(root):
    """Skips the Mac tools at the top of the SDK folder. A package may have a folder
    of the same name deeper down, such as analyzer/lib/dart, and keeps it."""
    patterns = shutil.ignore_patterns('sdk.json', 'report.json', 'dart', 'dart2bytecode_*.snapshot',
                                      'validator')
    top = Path(root).resolve()

    def ignore(directory, names):
        return patterns(directory, names) if Path(directory).resolve() == top else set()
    return ignore


def check_revision(bundle, expected):
    revision = json.loads((bundle / 'manifest.json').read_text()).get('dartRevision')
    if expected and revision != expected:
        raise SystemExit(f'The engine bundle was built from Dart {revision}, but the Mac SDK was built '
                         f'from {expected}. Use the bundle for that revision.')


def build_validator(engine, tools, folder, work):
    """The module check for Windows: the check program and the patched engine from
    the bundle, and the app the engine runs, in validator/ as the server expects them."""
    needed = {name: engine / name for name in
              ('flutter_engine.dll', 'icudtl.dat', 'gen_snapshot.exe', 'module-check.exe', 'args.gn')}
    for name, path in needed.items():
        if not path.is_file():
            raise SystemExit(f'{engine} has no {name}. The engine bundle is incomplete.')
    if 'dart_dynamic_modules = true' not in needed['args.gn'].read_text():
        raise SystemExit('The engine must be built with --dart-dynamic-modules.')
    program = folder / 'sources/validate_module.dart'
    if not program.is_file():
        raise SystemExit('The Mac SDK has no sources/validate_module.dart. Package it again '
                         'with the current package_runner_sdk.py.')
    validator = folder / 'validator'
    (validator / 'assets').mkdir(parents=True, exist_ok=True)
    for name in ('module-check.exe', 'flutter_engine.dll', 'icudtl.dat'):
        shutil.copy2(needed[name], validator / name)
    # The app the engine runs, compiled here for this engine's VM.
    common = ['--target', 'flutter', '--packages', folder / 'packages.json',
              '-Ddart.vm.profile=false', '-Ddart.vm.product=true',
              '--platform', folder / 'engine/flutter_patched_sdk/platform_strong.dill']
    compile_host(tool(tools, 'dartaotruntime_product'), tools / 'gen/gen_kernel_aot.dart.snapshot',
                 common, folder / 'sources/dynamic_interface.yaml', program, work,
                 'validate-module.dill', 'aot', 'validate-module.log')
    run([needed['gen_snapshot.exe'], '--snapshot-kind=app-aot-elf',
         f'--elf={validator / "validate_module.snapshot"}', work / 'validate-module.dill'],
        work, work / 'validate-module-snapshot.log', timeout=1800)
    return {'host': 'validator/module-check.exe', 'engine': 'validator/flutter_engine.dll',
            'icu': 'validator/icudtl.dat', 'snapshot': 'validator/validate_module.snapshot',
            'assets': 'validator/assets'}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--base-sdk', type=Path, required=True, help='the Mac SDK, as an archive or a folder')
    parser.add_argument('--engine-bundle', type=Path, required=True,
                        help='the unpacked Windows engine bundle (Dart tools, and the engine for the module check)')
    parser.add_argument('--dart-source', type=Path,
                        help='the Dart SDK checkout at the pinned revision. The bytecode compilers are built from '
                             'its sources, so the bundle\'s tools are placed in <source>\\out\\ProductX64')
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--version', required=True)
    args = parser.parse_args()

    out = args.output.resolve()
    bundle = args.engine_bundle.resolve()
    if not (bundle / 'manifest.json').is_file():
        parser.error(f'{bundle} has no manifest.json. Unpack the engine bundle there.')
    tools = bundle / 'tools'
    engine = bundle / 'engine'
    if args.dart_source:
        # The compilers are built from the Dart sources, and find them two folders
        # above the tools. Put the bundle's tools where the checkout expects its build.
        source = args.dart_source.resolve()
        if not (source / '.dart_tool/package_config.json').is_file():
            parser.error(f'{source} has no .dart_tool/package_config.json. Use a Dart SDK checkout after gclient sync.')
        placed = source / 'out' / 'ProductX64'
        shutil.copytree(tools, placed, dirs_exist_ok=True)
        tools = placed
    for name in ['dartaotruntime_product', 'gen_snapshot_product']:
        if not tool(tools, name).is_file():
            parser.error(f'{tools} has no {name}. The engine bundle is incomplete.')
    for name in ['vm_platform.dill', 'gen/gen_kernel_aot.dart.snapshot']:
        if not (tools / name).is_file():
            parser.error(f'{tools} has no {name}.')
    if out.exists() and any(out.iterdir()):
        parser.error('Choose a new output folder.')
    out.mkdir(parents=True, exist_ok=True)

    work = Path(tempfile.mkdtemp(prefix='zapbird-windows-', dir=out))
    base = unpack(args.base_sdk.resolve(), work)
    manifest = json.loads((base / 'sdk.json').read_text())
    report = json.loads((base / 'report.json').read_text())
    check_revision(bundle, report.get('dartRevision'))

    # The compilers must name the patch helper library as the runner's engine does. The base SDK
    # records it (see rebuild_sdk_compilers.py); an SDK that does not says the current name.
    prepare_runner_release.PATCH_LIBRARY = report.get('patchLibrary', prepare_runner_release.TEMPLATE_PATCH_LIBRARY)
    print(f'Patch library: {prepare_runner_release.PATCH_LIBRARY}')
    build = work / 'build'
    build.mkdir()
    modules, _ = build_module_compiler(tools, build)
    resident, _ = build_resident_compiler(tools, build)

    name = f"{manifest['name']}-{COMPUTER}"
    folder = out / name
    # The Mac module check cannot run here; a Windows one is built below.
    shutil.copytree(base, folder, ignore=skip_mac_files(base))
    runtime = tool(tools, 'dartaotruntime_product')
    (folder / 'dart').mkdir()
    shutil.copy2(runtime, folder / 'dart' / 'dartaotruntime_product.exe')
    shutil.copy2(modules, folder / 'dart2bytecode_modules.snapshot')
    shutil.copy2(resident, folder / 'dart2bytecode_resident.snapshot')

    artifacts = {
        'dart/dartaotruntime_product.exe': sha256(folder / 'dart/dartaotruntime_product.exe'),
        'engine/flutter_patched_sdk/platform_strong.dill':
            report['compilerArtifacts']['engine/flutter_patched_sdk/platform_strong.dill'],
        'dart2bytecode_modules.snapshot': sha256(folder / 'dart2bytecode_modules.snapshot'),
        'dart2bytecode_resident.snapshot': sha256(folder / 'dart2bytecode_resident.snapshot'),
    }
    report.pop('moduleValidator', None)
    if engine.is_dir():
        names = build_validator(engine, tools, folder, build)
        report['moduleValidator'] = names
        for key in ('host', 'engine', 'icu', 'snapshot'):
            artifacts[names[key]] = sha256(folder / names[key])
    else:
        print('The bundle has no engine folder: this SDK has no module check, so every save is a full reload.')
    report['compilerArtifacts'] = artifacts
    (folder / 'report.json').write_text(json.dumps(report, indent=2))

    files = {}
    for path in sorted(folder.rglob('*')):
        if path.is_file() and path.name != 'sdk.json':
            files[path.relative_to(folder).as_posix()] = sha256(path)
    manifest.update(name=name, version=args.version, platform=COMPUTER, files=files)
    (folder / 'sdk.json').write_text(json.dumps(manifest, indent=2))

    archive = out / f'{name}.tar.gz'
    with tarfile.open(archive, 'w:gz') as tar:
        for path in sorted(folder.rglob('*')) + [folder]:
            arcname = name if path == folder else f'{name}/{path.relative_to(folder).as_posix()}'
            info = tar.gettarinfo(str(path), arcname=arcname)
            info.uid = info.gid = 0
            info.uname = info.gname = ''
            info.mtime = 0
            info.mode = 0o755 if info.isdir() else 0o644
            if info.isreg():
                with open(path, 'rb') as handle:
                    tar.addfile(info, handle)
            elif info.isdir():
                tar.addfile(info)
    (out / f'{name}.tar.gz.sha256').write_text(f'{sha256(archive)}  {archive.name}\n')
    shutil.rmtree(work)
    print(f'SDK folder: {folder}')
    print(f'Archive:    {archive} ({archive.stat().st_size // (1 << 20)} MB)')
    print(f"Runner build: {manifest['host']}")
    print('Publish it with publish_sdk.py, from a computer that has the signing key.')


if __name__ == '__main__':
    main()
