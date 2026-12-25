import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess

from common import ROOT, digest, run

IOS = ROOT / 'apps/runner/ios'
EMBED = ROOT / 'tooling/release_runtime/runner/embed.sh'


def assemble(output):
    """Copies the runner's iOS project and makes it embed the prepared frameworks.

    The runner's own project is left alone. The Flutter tool's build phases are
    replaced with ones that embed the custom engine and the compiled host, so
    nothing is rebuilt against the standard engine. Pods and plugins are the
    runner's own.
    """
    # CocoaPods writes paths in the Pods project relative to where the runner
    # lives, so the copy must be as deep in the file system as the original.
    extra = len(IOS.parts) - len((output / 'ios').parts)
    if extra < 0:
        raise ValueError('Choose an output folder nearer the file system root')
    ios = output.joinpath(*(['tree'] + ['_'] * (extra - 1)), 'ios') if extra else output / 'ios'
    if (output / 'tree').exists():
        shutil.rmtree(output / 'tree')
    ios.parent.mkdir(parents=True, exist_ok=True)
    if ios.exists():
        shutil.rmtree(ios)
    shutil.copytree(IOS, ios, symlinks=True, ignore=shutil.ignore_patterns('build', 'DerivedData'))
    # The plugin links are relative to where the runner lives. Point them at the
    # same places from here.
    for link in ios.rglob('*'):
        if link.is_symlink():
            target = (IOS / link.relative_to(ios)).resolve()
            link.unlink()
            os.symlink(target, link)
    shutil.copy2(EMBED, ios / 'embed.sh')
    # The build phases look for the frameworks next to the iOS folder.
    link = ios.parent / 'artifacts'
    if link.is_symlink() or link.exists():
        link.unlink()
    os.symlink(output / 'artifacts', link)
    pbx = ios / 'Runner.xcodeproj/project.pbxproj'
    text = pbx.read_text()
    text = re.sub(r'\s*DEVELOPMENT_TEAM = [^;]+;', '', text)
    text = text.replace('/bin/sh \\"$FLUTTER_ROOT/packages/flutter_tools/bin/xcode_backend.sh\\" embed_and_thin',
                        '/bin/sh \\"$PROJECT_DIR/embed.sh\\"')
    text = text.replace('/bin/sh \\"$FLUTTER_ROOT/packages/flutter_tools/bin/xcode_backend.sh\\" build',
                        'test -f \\"$PROJECT_DIR/../artifacts/App.framework/App\\"')
    if 'xcode_backend.sh' in text:
        raise ValueError('Unexpected Flutter build phases in the runner project')
    pbx.write_text(text)
    # The Flutter tool normally points the app at the engine it built with. Point it
    # at the prepared frameworks, as the research prototype does.
    for name in ['Release.xcconfig', 'Debug.xcconfig']:
        config = ios / 'Flutter' / name
        config.write_text(config.read_text() + '\nFRAMEWORK_SEARCH_PATHS = $(inherited) $(PROJECT_DIR)/../artifacts\n'
                          'OTHER_LDFLAGS = $(inherited) -framework Flutter -framework App\n'
                          'ENABLE_USER_SCRIPT_SANDBOXING = NO\n')
    return ios


def build(output, derived, report):
    artifacts = output / 'artifacts'
    host, engine = artifacts / 'App.framework/App', artifacts / 'Flutter.framework/Flutter'
    if digest(host) != report['hostHash'] or digest(engine) != report['engineHash']:
        raise ValueError('Prepared host or engine changed')
    ios = assemble(output)
    # The copy has no Pods yet. They are the versions the runner's Podfile.lock pins.
    if not (ios / 'Pods').is_dir():
        # The Podfile finds the plugins in a file next to the iOS folder.
        shutil.copy2(IOS.parent / '.flutter-plugins-dependencies', ios.parent / '.flutter-plugins-dependencies')
        run(['pod', 'install', '--no-repo-update'], ios, output / 'pod-install.log', timeout=3600)
    run(['xcodebuild', '-workspace', ios / 'Runner.xcworkspace', '-scheme', 'Runner',
         '-configuration', 'Release', '-sdk', 'iphoneos', '-destination', 'generic/platform=iOS',
         '-derivedDataPath', derived, 'CODE_SIGNING_ALLOWED=NO', 'CODE_SIGNING_REQUIRED=NO',
         'build'], ios, output / 'xcodebuild.log', timeout=3600)
    app = derived / 'Build/Products/Release-iphoneos/Runner.app'
    for relative, expected in [('Frameworks/App.framework/App', report['hostHash']),
                               ('Frameworks/Flutter.framework/Flutter', report['engineHash'])]:
        if digest(app / relative) != expected:
            raise ValueError(f'Embedded framework differs: {relative}')
    assets = app / 'Frameworks/App.framework/flutter_assets'
    for relative, expected in report['bundledAssets'].items():
        if digest(assets / relative) != expected:
            raise ValueError(f'Embedded asset differs: {relative}')
    for framework in sorted((artifacts / 'NativeAssets').glob('*.framework')):
        name = framework.name[:-len('.framework')]
        if digest(app / 'Frameworks' / framework.name / name) != digest(framework / name):
            raise ValueError(f'Embedded native asset differs: {framework.name}')
    if list(app.rglob('*.bytecode')) or list(app.rglob('kernel_blob.bin')):
        raise ValueError('Project code was bundled in the app')
    description = run(['file', app / 'Runner'], output, output / 'app-architecture.log')
    if 'arm64' not in description or 'Mach-O' not in description:
        raise ValueError('App binary is not ARM64 Mach-O')
    run(['otool', '-L', app / 'Runner'], output, output / 'app-libraries.log')
    report.update(status='Unsigned runner release build passed; device execution unproven',
                  unsignedBuildProven=True, appPath=str(app), appBinaryHash=digest(app / 'Runner'))


def main():
    parser = argparse.ArgumentParser(description='Build the prepared runner as an unsigned iPhone app.')
    for name in ['output', 'derived-data']:
        parser.add_argument('--' + name, type=Path, required=True)
    args = parser.parse_args()
    output, derived = args.output.resolve(), args.derived_data.resolve()
    path = output / 'report.json'
    report = json.loads(path.read_text())
    if 'hostHash' not in report or 'engineHash' not in report:
        parser.error('Prepare the runner with --stage app first')
    protected = [Path(p) for p in report.get('paths', {}).values()]
    for other in [output, ROOT, *protected]:
        if other != output and (derived.is_relative_to(other) or other.is_relative_to(derived)):
            parser.error('Use a separate derived-data folder')
    if derived.is_relative_to(output) or output.is_relative_to(derived):
        parser.error('Use a separate derived-data folder')
    report.pop('error', None)
    report['unsignedBuildProven'] = False
    try:
        build(output, derived, report)
    except (OSError, ValueError, RuntimeError, subprocess.TimeoutExpired) as error:
        report.update(status='Unsigned build blocked', unsignedBuildProven=False, error=str(error))
    path.write_text(json.dumps(report, indent=2) + '\n')
    print(report['status'])
    if 'error' in report:
        print(report['error'])
    return 0 if report.get('unsignedBuildProven') else 1


if __name__ == '__main__':
    raise SystemExit(main())
