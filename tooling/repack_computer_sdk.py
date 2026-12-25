#!/usr/bin/env python3
"""Makes the SDK for one runner build on another kind of computer.

An SDK holds two kinds of files. The host description (the compiled runner program, the
platform dill, the interface and the packages) belongs to one runner build and decides
its build id. The native tools (the Dart runtime, the two bytecode compilers and the
module check) belong to one kind of computer and are built from the pinned Dart revision
and the compiler sources, which change rarely.

The Android runner is built on Linux in CI, so its SDK there holds Linux tools. This takes
the host description from that SDK and the native tools from an SDK already made for the
computer you want, and packs them as one SDK for the Android runner's build.

  python3 tooling/repack_computer_sdk.py \\
    --host-sdk zapbird-sdk-1.0.0-671fc085e4f7.tar.gz \\
    --tools-sdk ~/.zapbird/sdk/zapbird-sdk-1.0.0-edd7289fb1be \\
    --output out

It refuses when the tools were built from other revisions or compiler sources than the
host description, because the compilers would then not fit the runner.
"""
import argparse
import json
import shutil
import sys
import tarfile
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from package_runner_sdk import sha256  # noqa: E402

# What the native tools were compiled from. All must be the same in both SDKs.
SAME_IN_REPORTS = ('dartRevision', 'flutterRevision', 'moduleCompilerSourceHash',
                   'residentCompilerSourceHash', 'dynamicInterfaceHash')
TOOLS = ('dart', 'dart2bytecode_modules.snapshot', 'dart2bytecode_resident.snapshot', 'validator',
         'sources/validate_module.dart')


def unpack(source, scratch):
    """The SDK folder inside [source], an archive or a folder."""
    if source.is_dir():
        return source
    with tarfile.open(source) as archive:
        archive.extractall(scratch, filter='data')
    folders = [p for p in scratch.iterdir() if p.is_dir()]
    if len(folders) != 1:
        sys.exit(f'{source} is not one SDK folder')
    return folders[0]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--host-sdk', type=Path, required=True)
    parser.add_argument('--tools-sdk', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()

    with tempfile.TemporaryDirectory() as scratch:
        scratch = Path(scratch)
        (scratch / 'host').mkdir()
        (scratch / 'tools').mkdir()
        host = unpack(args.host_sdk.expanduser().resolve(), scratch / 'host')
        tools = unpack(args.tools_sdk.expanduser().resolve(), scratch / 'tools')
        host_report = json.loads((host / 'report.json').read_text())
        tools_report = json.loads((tools / 'report.json').read_text())
        differ = [k for k in SAME_IN_REPORTS if host_report.get(k) != tools_report.get(k)]
        if differ:
            sys.exit(f'These differ between the two SDKs: {", ".join(differ)}. '
                     'The tools do not fit this runner build.')
        host_manifest = json.loads((host / 'sdk.json').read_text())
        tools_manifest = json.loads((tools / 'sdk.json').read_text())

        # A name for a computer other than the Mac ends with it, as in ...-windows-x64.
        suffix = tools_manifest['name'].split(tools_manifest['host'][:12], 1)[1]
        name = host_manifest['name'] + suffix
        out = args.output.expanduser().resolve()
        folder = out / name
        if folder.exists():
            shutil.rmtree(folder)
        out.mkdir(parents=True, exist_ok=True)
        shutil.copytree(host, folder, symlinks=True)
        for part in TOOLS:
            target = folder / part
            if target.is_dir():
                shutil.rmtree(target)
            elif target.exists():
                target.unlink()
            source = tools / part
            if not source.exists():
                sys.exit(f'The tools SDK has no {part}')
            target.parent.mkdir(parents=True, exist_ok=True)
            if source.is_dir():
                shutil.copytree(source, target, symlinks=True)
            else:
                shutil.copy2(source, target)

        # The compilers are checked against these hashes when the SDK is installed.
        artifacts = {path: sha256(folder / path) for path in tools_report['compilerArtifacts']}
        report = json.loads((folder / 'report.json').read_text())
        report['compilerArtifacts'] = artifacts
        # What the swapped-in compilers can do.
        report['patchFieldValues'] = tools_report.get('patchFieldValues', False)
        # The module check is one of the native tools, so the report must point at it. Without
        # this entry the server offers no patch and every save is a full reload.
        if tools_report.get('moduleValidator'):
            report['moduleValidator'] = tools_report['moduleValidator']
        else:
            report.pop('moduleValidator', None)
        (folder / 'report.json').write_text(json.dumps(report, indent=2))

        files = {}
        for path in sorted(folder.rglob('*')):
            if path.is_file() and path.name != 'sdk.json':
                files[path.relative_to(folder).as_posix()] = sha256(path)
        manifest = dict(host_manifest, name=name, platform=tools_manifest['platform'], files=files)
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
        print(f'Platform:   {manifest["platform"]}  build {manifest["host"][:12]}')


if __name__ == '__main__':
    main()
