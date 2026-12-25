#!/usr/bin/env python3
"""Makes the Windows SDK for a new runner build from the one for an earlier build.

Most of an SDK is the same on every computer. Only the Dart runtime, the two
bytecode compilers and the module check are native code, and they are compiled from
things that change rarely: the pinned Dart revision, the module compiler sources, the
dynamic interface and the validator program. When a runner build changes none of
those (a change to the runner's own screens, for example), the Windows parts of the
earlier SDK are still the right ones, and this packs them with the new build's files.
It refuses when any of those differ; then build the SDK with build_windows_sdk.py.

  python3 tooling/repack_windows_sdk.py \\
    --old-host ios10 --new-host ios11 \\
    --old-windows-sdk zapbird-sdk-0.5.0-patch7-09e4d4e8c820-windows-x64.tar.gz \\
    --new-mac-sdk zapbird-sdk-0.5.0-patch8-b65d7727ca02 \\
    --output out --version 0.5.0-patch8

--old-host and --new-host are the folders prepare_runner_release.py wrote for the two
builds. The old Windows SDK and the new Mac SDK are archives or folders.
"""
import argparse
import json
import shutil
import sys
import tarfile
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from build_windows_sdk import COMPUTER, skip_mac_files, unpack  # noqa: E402
from package_runner_sdk import sha256  # noqa: E402

# What the Windows programs were compiled from. All must be the same.
SAME_IN_REPORTS = ('dartRevision', 'flutterRevision', 'moduleCompilerSourceHash',
                   'residentCompilerSourceHash', 'dynamicInterfaceHash')
SAME_FILES = ('sources/validate_module.dart', 'sources/dynamic_interface.yaml',
              'engine/flutter_patched_sdk/platform_strong.dill')
WINDOWS_PARTS = ('dart', 'dart2bytecode_modules.snapshot', 'dart2bytecode_resident.snapshot', 'validator')


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--old-host', type=Path, required=True)
    parser.add_argument('--new-host', type=Path, required=True)
    parser.add_argument('--old-windows-sdk', type=Path, required=True)
    parser.add_argument('--new-mac-sdk', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--version', required=True)
    args = parser.parse_args()

    old = json.loads((args.old_host / 'report.json').read_text())
    new = json.loads((args.new_host / 'report.json').read_text())
    differ = [key for key in SAME_IN_REPORTS if old.get(key) != new.get(key)]
    if differ:
        sys.exit(f'These differ between the two builds: {", ".join(differ)}. '
                 'The Windows programs of the old SDK do not fit; build with build_windows_sdk.py.')

    out = args.output.resolve()
    if out.exists() and any(out.iterdir()):
        parser.error('Choose a new output folder.')
    out.mkdir(parents=True, exist_ok=True)
    work = Path(tempfile.mkdtemp(prefix='zapbird-repack-', dir=out))
    (work / 'old').mkdir()
    (work / 'new').mkdir()
    old_windows = unpack(args.old_windows_sdk.resolve(), work / 'old')
    mac = unpack(args.new_mac_sdk.resolve(), work / 'new')

    for relative in SAME_FILES:
        if sha256(old_windows / relative) != sha256(mac / relative):
            sys.exit(f'{relative} differs between the old Windows SDK and the new Mac SDK.')
    for part in WINDOWS_PARTS:
        if not (old_windows / part).exists():
            sys.exit(f'The old Windows SDK has no {part}.')

    manifest = json.loads((mac / 'sdk.json').read_text())
    report = json.loads((mac / 'report.json').read_text())
    old_report = json.loads((old_windows / 'report.json').read_text())
    name = f"{manifest['name']}-{COMPUTER}"
    folder = out / name
    shutil.copytree(mac, folder, ignore=skip_mac_files(mac))
    for part in WINDOWS_PARTS:
        source, target = old_windows / part, folder / part
        if source.is_dir():
            shutil.copytree(source, target)
        else:
            shutil.copy2(source, target)

    # The report names the programs the SDK ships; for Windows those are the ones copied.
    report['compilerArtifacts'] = old_report['compilerArtifacts']
    if 'moduleValidator' in old_report:
        report['moduleValidator'] = old_report['moduleValidator']
    else:
        report.pop('moduleValidator', None)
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


if __name__ == '__main__':
    main()
