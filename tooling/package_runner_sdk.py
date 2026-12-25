#!/usr/bin/env python3
"""Packs a prepared runner host into a relocatable, versioned SDK archive.

The host that `prepare_runner_release.py` writes names files by absolute path on
the machine that built it. This copies what compiling a project needs - the
pinned compiler, the host description, the interface and the library sources of
the host's packages - into one folder with relative paths, lists a hash of every
file in `sdk.json`, and packs it. `zapbird sdk install` unpacks and checks it.
"""
import argparse
import hashlib
import json
import platform
import shutil
import subprocess
import sys
import tarfile
import urllib.parse
from pathlib import Path


def sha256(path):
    digest = hashlib.sha256()
    with open(path, 'rb') as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b''):
            digest.update(chunk)
    return digest.hexdigest()


def copy_file(source, target):
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(source, target)


def relocate_packages(config_path, destination):
    """Copies each package's library folder in and points the config at it."""
    config = json.loads(config_path.read_text())
    base = config_path.parent
    packages = []
    skipped = []
    for package in config['packages']:
        root_uri = package['rootUri']
        if root_uri.startswith('file://'):
            root = Path(urllib.parse.unquote(urllib.parse.urlparse(root_uri).path))
        else:
            root = (base / urllib.parse.unquote(root_uri)).resolve()
        package_uri = package.get('packageUri', 'lib/')
        library = root / package_uri
        if not library.is_dir():
            skipped.append(package['name'])
            continue
        target = Path('packages') / package['name']
        shutil.copytree(library, destination / target / package_uri.rstrip('/'),
                        symlinks=False, ignore_dangling_symlinks=True)
        entry = dict(package)
        entry['rootUri'] = str(target)
        packages.append(entry)
    config['packages'] = packages
    return config, skipped


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--host', required=True, type=Path,
                        help='the folder prepare_runner_release.py wrote')
    parser.add_argument('--output', required=True, type=Path,
                        help='where to write the SDK folder and its archive')
    parser.add_argument('--version', required=True,
                        help='the SDK version, such as 0.3.0')
    args = parser.parse_args()

    host = args.host.resolve()
    report = json.loads((host / 'report.json').read_text())
    if report.get('applicationCompatibilityProfile') is not True:
        sys.exit('This host was not prepared with the compatibility profile.')
    digest = hashlib.sha256(
        f"{report['hostImportHash']}:{report['dynamicInterfaceHash']}".encode()
    ).hexdigest()
    name = f"zapbird-sdk-{args.version}-{digest[:12]}"
    out = args.output.resolve()
    folder = out / name
    if folder.exists():
        shutil.rmtree(folder)
    folder.mkdir(parents=True)

    dart_build = Path(report['paths']['dartBuild'])
    engine_build = Path(report['paths']['engineBuild'])
    copy_file(dart_build / 'dartaotruntime_product', folder / 'dart/dartaotruntime_product')
    copy_file(engine_build / 'flutter_patched_sdk/platform_strong.dill',
              folder / 'engine/flutter_patched_sdk/platform_strong.dill')
    copy_file(Path(report['moduleCompiler']), folder / 'dart2bytecode_modules.snapshot')
    copy_file(Path(report['residentCompiler']), folder / 'dart2bytecode_resident.snapshot')
    check = report.get('moduleValidator')
    if check:
        # The check host, a macOS engine and the app it runs. The engine and its
        # data are copied as they are; the host finds them next to itself.
        copy_file(Path(check['host']), folder / 'validator/module-check')
        copy_file(Path(check['engine']), folder / 'validator/FlutterEmbedder')
        copy_file(Path(check['icu']), folder / 'validator/icudtl.dat')
        copy_file(Path(check['snapshot']), folder / 'validator/validate_module.snapshot')
        (folder / 'validator/assets').mkdir(parents=True, exist_ok=True)
    copy_file(host / 'host-no-aot.dill', folder / 'host-no-aot.dill')
    copy_file(host / 'sources/dynamic_interface.yaml', folder / 'sources/dynamic_interface.yaml')
    # The source of the module check's app, so a Windows SDK made from this one
    # can build the same check for a Windows engine (build_windows_sdk.py).
    if (host / 'sources/validate_module.dart').is_file():
        copy_file(host / 'sources/validate_module.dart', folder / 'sources/validate_module.dart')

    config, skipped = relocate_packages(host / 'packages.json', folder)
    (folder / 'packages.json').write_text(json.dumps(config, indent=2))

    relocated = {
        key: report[key]
        for key in (
            'status', 'flutterRevision', 'dartRevision', 'applicationCompatibilityProfile',
            'hostImportHash', 'dynamicInterfaceHash', 'bundledPackages',
            'transitiveLibraries', 'nativePlugins', 'targetPlatform', 'pluginRegistrantHash', 'residentCompilerSourceHash',
        )
        if key in report
    }
    relocated['paths'] = {'dartBuild': 'dart', 'engineBuild': 'engine'}
    relocated['moduleCompiler'] = 'dart2bytecode_modules.snapshot'
    relocated['residentCompiler'] = 'dart2bytecode_resident.snapshot'
    if check:
        relocated['moduleValidator'] = {
            'host': 'validator/module-check', 'engine': 'validator/FlutterEmbedder',
            'icu': 'validator/icudtl.dat', 'snapshot': 'validator/validate_module.snapshot',
            'assets': 'validator/assets'}
    relocated['packageConfigHash'] = sha256(folder / 'packages.json')
    relocated['compilerArtifacts'] = {
        path: sha256(folder / path)
        for path in (
            'dart/dartaotruntime_product',
            'engine/flutter_patched_sdk/platform_strong.dill',
            'dart2bytecode_modules.snapshot',
            'dart2bytecode_resident.snapshot',
            *(['validator/module-check', 'validator/FlutterEmbedder', 'validator/icudtl.dat',
               'validator/validate_module.snapshot'] if check else []),
        )
    }
    (folder / 'report.json').write_text(json.dumps(relocated, indent=2))

    files = {}
    for path in sorted(folder.rglob('*')):
        if path.is_file() and path.name != 'sdk.json':
            files[path.relative_to(folder).as_posix()] = sha256(path)
    manifest = {
        'schemaVersion': 1,
        'name': name,
        'version': args.version,
        'host': digest,
        'targetPlatform': report.get('targetPlatform', 'ios'),
        'flutterRevision': report.get('flutterRevision'),
        'dartRevision': report.get('dartRevision'),
        'platform': f'{platform.system().lower()}-{platform.machine().lower()}',
        'files': files,
    }
    (folder / 'sdk.json').write_text(json.dumps(manifest, indent=2))

    archive = out / f'{name}.tar.gz'
    with tarfile.open(archive, 'w:gz') as tar:
        for path in sorted(folder.rglob('*')) + [folder]:
            info = tar.gettarinfo(str(path), arcname=f'{name}/{path.relative_to(folder).as_posix()}'
                                  if path != folder else name)
            info.uid = info.gid = 0
            info.uname = info.gname = ''
            info.mtime = 0
            if info.isreg():
                with open(path, 'rb') as handle:
                    tar.addfile(info, handle)
            elif info.isdir():
                tar.addfile(info)
    (out / f'{name}.tar.gz.sha256').write_text(f'{sha256(archive)}  {archive.name}\n')
    print(f'SDK folder: {folder}')
    print(f'Archive:    {archive} ({archive.stat().st_size // (1 << 20)} MB)')
    if skipped:
        print(f'Packages without a library folder, left out: {len(skipped)}')
    print(f'Runner build: {digest}')


if __name__ == '__main__':
    main()
