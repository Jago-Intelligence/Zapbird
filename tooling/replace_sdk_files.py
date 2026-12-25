#!/usr/bin/env python3
"""Puts other files into a packed SDK and writes it again with its hashes updated.

This is for a file that belongs to one kind of computer and is built apart from the SDK,
such as the Windows module check engine (validator/flutter_engine.dll).

  python3 tooling/replace_sdk_files.py \\
    --sdk zapbird-sdk-1.0.1-edd7289fb1be-windows-x64.tar.gz \\
    --replace validator/flutter_engine.dll=flutter_engine.dll \\
    --output out

Each --replace is the path inside the SDK, an equals sign and the new file. The path must
exist in the SDK already. The SDK keeps its name and version, so use it before the SDK is
published. report.json keeps its other entries; sdk.json lists every file again.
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


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--sdk', type=Path, required=True, help='the SDK archive')
    parser.add_argument('--replace', action='append', required=True, metavar='PATH=FILE')
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()

    replacements = {}
    for item in args.replace:
        path, _, source = item.partition('=')
        source = Path(source).expanduser()
        if not path or not source.is_file():
            parser.error(f'{item}: give a path inside the SDK and a file that exists')
        replacements[path] = source

    with tempfile.TemporaryDirectory() as scratch:
        scratch = Path(scratch)
        with tarfile.open(args.sdk.expanduser()) as archive:
            archive.extractall(scratch, filter='data')
        folders = [p for p in scratch.iterdir() if p.is_dir()]
        if len(folders) != 1:
            sys.exit(f'{args.sdk} is not one SDK folder')
        folder = folders[0]
        manifest = json.loads((folder / 'sdk.json').read_text())
        report = json.loads((folder / 'report.json').read_text())
        for path, source in replacements.items():
            target = folder / path
            if not target.is_file():
                sys.exit(f'The SDK has no {path}')
            before = sha256(target)
            shutil.copy2(source, target)
            after = sha256(target)
            artifacts = report.get('compilerArtifacts', {})
            if path in artifacts:
                artifacts[path] = after
            print(f'{path}: {before[:12]} -> {after[:12]}')
        (folder / 'report.json').write_text(json.dumps(report, indent=2))
        files = {}
        for path in sorted(folder.rglob('*')):
            if path.is_file() and path.name != 'sdk.json':
                files[path.relative_to(folder).as_posix()] = sha256(path)
        manifest['files'] = files
        (folder / 'sdk.json').write_text(json.dumps(manifest, indent=2))

        name = manifest['name']
        out = args.output.expanduser().resolve()
        out.mkdir(parents=True, exist_ok=True)
        archive_path = out / f'{name}.tar.gz'
        with tarfile.open(archive_path, 'w:gz') as tar:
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
        (out / f'{name}.tar.gz.sha256').write_text(f'{sha256(archive_path)}  {archive_path.name}\n')
        print(f'Archive: {archive_path} ({archive_path.stat().st_size // (1 << 20)} MB)')


if __name__ == '__main__':
    main()
