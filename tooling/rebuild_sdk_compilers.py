#!/usr/bin/env python3
"""Rebuilds the two bytecode compilers of an SDK for another patch library name, and packs
the result as a new version of that SDK.

A general-body patch is written in a helper library that the runner's engine looks up by
name. The iOS runner that was submitted to the App Store has an engine built before the
product was renamed, so it looks for fluttergo_patch, while the compilers built since write
zapbird_patch and every structural edit then falls back to a full reload. The runner cannot
change without a new review, but the compilers are on the computer, so this builds them
with the name that engine expects. The runner build id does not change.

  python3 tooling/rebuild_sdk_compilers.py \\
    --sdk ~/.zapbird/sdk/zapbird-sdk-1.0.0-edd7289fb1be \\
    --dart-build <dart-tools-build-folder> \\
    --patch-library fluttergo_patch --version 1.0.1 --output out

--dart-build is the Dart tools build the SDK was made with, for the computer you run this on.
It comes from the pinned Dart revision, built outside this repository.
Run it on that computer: only the two compilers are replaced, so the SDK's module check
stays as it was. Without --patch-library the SDK keeps the name it records.
"""
import argparse
import json
import shutil
import sys
import tarfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import prepare_runner_release as prepare  # noqa: E402
from package_runner_sdk import sha256  # noqa: E402


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--sdk', type=Path, required=True, help='the installed SDK folder to start from')
    parser.add_argument('--dart-build', type=Path, required=True)
    parser.add_argument('--patch-library',
                        help='default: the name the SDK records, else the current one')
    parser.add_argument('--version', required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()

    sdk = args.sdk.expanduser().resolve()
    tools = args.dart_build.expanduser().resolve()
    out = args.output.expanduser().resolve()
    manifest = json.loads((sdk / 'sdk.json').read_text())
    report = json.loads((sdk / 'report.json').read_text())
    # An SDK for a computer other than the Mac ends with it, as in ...-windows-x64.
    host = manifest['host'][:12]
    name = f'zapbird-sdk-{args.version}-{host}{manifest["name"].split(host, 1)[1]}'
    patch_library = args.patch_library or report.get('patchLibrary', prepare.TEMPLATE_PATCH_LIBRARY)
    print(f'Patch library: {patch_library}')
    work = out / 'compilers'
    if work.exists():
        shutil.rmtree(work)
    work.mkdir(parents=True)

    prepare.PATCH_LIBRARY = patch_library
    modules, modules_source = prepare.build_module_compiler(tools, work)
    resident, resident_source = prepare.build_resident_compiler(tools, work)

    folder = out / name
    if folder.exists():
        shutil.rmtree(folder)
    shutil.copytree(sdk, folder, symlinks=True)
    shutil.copy2(modules, folder / 'dart2bytecode_modules.snapshot')
    shutil.copy2(resident, folder / 'dart2bytecode_resident.snapshot')

    artifacts = report.get('compilerArtifacts', {})
    for path in ('dart2bytecode_modules.snapshot', 'dart2bytecode_resident.snapshot'):
        artifacts[path] = sha256(folder / path)
    report['compilerArtifacts'] = artifacts
    report['moduleCompilerSourceHash'] = modules_source
    report['residentCompilerSourceHash'] = resident_source
    report['patchLibrary'] = patch_library
    report['patchFieldValues'] = True
    (folder / 'report.json').write_text(json.dumps(report, indent=2))

    files = {}
    for path in sorted(folder.rglob('*')):
        if path.is_file() and path.name != 'sdk.json':
            files[path.relative_to(folder).as_posix()] = sha256(path)
    manifest.update(name=name, version=args.version, files=files)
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


if __name__ == '__main__':
    main()
