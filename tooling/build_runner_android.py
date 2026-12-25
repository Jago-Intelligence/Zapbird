import argparse
import json
import os
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

from common import ROOT, digest, run

RUNNER = ROOT / 'apps/runner'
LIBRARIES = {'lib/arm64-v8a/libapp.so': 'arm64-v8a/libapp.so',
             'lib/arm64-v8a/libflutter.so': 'arm64-v8a/libflutter.so'}
HOST_ASSET = 'assets/flutter_assets/zapbird_host.json'


def build_tool(name):
    """The newest build-tools version that has [name]."""
    sdk = Path(os.environ.get('ANDROID_HOME') or os.environ.get('ANDROID_SDK_ROOT')
               or Path.home() / 'Library/Android/sdk')
    found = sorted((sdk / 'build-tools').glob(f'*/{name}'))
    if not found:
        raise ValueError(f'Android build-tools has no {name}. Install build-tools with sdkmanager.')
    return found[-1]


def swap(source, target, artifacts, host_file, prefix=''):
    """Copies the package with the prepared host and engine in place of the ones the Flutter tool built.

    In an APK, native libraries stay uncompressed so the system can map them. In an app
    bundle everything is under [prefix], and the store makes the APKs.
    """
    libraries = {prefix + name: relative for name, relative in LIBRARIES.items()}
    host_asset = prefix + HOST_ASSET
    replaced = set()
    with zipfile.ZipFile(source) as read, zipfile.ZipFile(target, 'w') as write:
        for item in read.infolist():
            if item.filename.startswith('META-INF/'):
                continue
            if item.filename in libraries:
                data = (artifacts / libraries[item.filename]).read_bytes()
                replaced.add(item.filename)
            elif item.filename == host_asset:
                data = host_file.read_bytes()
                replaced.add(item.filename)
            else:
                data = read.read(item)
            stored = not prefix and item.filename.endswith('.so')
            kind = zipfile.ZIP_STORED if stored else item.compress_type
            write.writestr(zipfile.ZipInfo(item.filename, item.date_time), data, kind)
        if host_asset not in replaced:
            write.writestr(host_asset, host_file.read_bytes(), zipfile.ZIP_DEFLATED)
            replaced.add(host_asset)
    missing = (set(libraries) | {host_asset}) - replaced
    if missing:
        raise ValueError(f'The built package has no {sorted(missing)}')


def check_contents(package, artifacts, prefix=''):
    """No project code, one kind of chip, and the prepared libraries unchanged."""
    with zipfile.ZipFile(package) as archive:
        names = archive.namelist()
        if any(n.endswith('.bytecode') or n.endswith('kernel_blob.bin') for n in names):
            raise ValueError('Project code was bundled in the app')
        chips = {n[len(prefix):].split('/')[1] for n in names if n.startswith(prefix + 'lib/')}
        if chips != {'arm64-v8a'}:
            raise ValueError(f'The package must hold 64-bit ARM libraries alone, not {sorted(chips)}')
        for name, relative in LIBRARIES.items():
            if not prefix and archive.getinfo(name).compress_type != zipfile.ZIP_STORED:
                raise ValueError(f'{name} is compressed')
            if digest_bytes(archive.read(prefix + name)) != digest(artifacts / relative):
                raise ValueError(f'Embedded library differs: {name}')


def prepared(output, report):
    artifacts = output / 'artifacts'
    host, engine = artifacts / 'arm64-v8a/libapp.so', artifacts / 'arm64-v8a/libflutter.so'
    if digest(host) != report['hostHash'] or digest(engine) != report['engineHash']:
        raise ValueError('Prepared host or engine changed')
    return artifacts


def build_bundle(output, report):
    """An app bundle for the store, left unsigned: the upload key is not given to the build.

    Sign it where the key is, with the command this prints.
    """
    artifacts = prepared(output, report)
    stream(['flutter', 'build', 'appbundle', '--release', '--no-pub', '--no-tree-shake-icons', '-v',
            '--target-platform', 'android-arm64'],
           RUNNER, output / 'gradle-bundle.log', timeout=5400)
    built = RUNNER / 'build/app/outputs/bundle/release/app-release.aab'
    final = output / 'runner-android-unsigned.aab'
    swap(built, final, artifacts, artifacts / 'flutter_assets/zapbird_host.json', prefix='base/')
    check_contents(final, artifacts, prefix='base/')
    report.update(status='Unsigned Android app bundle built; device execution unproven',
                  bundlePath=str(final), bundleHash=digest(final))
    print('Sign it with your upload key; jarsigner asks for the password:\n'
          f'  jarsigner -sigalg SHA256withRSA -digestalg SHA-256 -keystore <upload-key.jks> '
          f'-signedjar runner-android.aab {final.name} <key-alias>')


def stream(command, cwd, log, timeout):
    """Runs [command] writing its output to [log] as it happens, so a stuck build still leaves a trace."""
    with log.open('w') as sink:
        process = subprocess.Popen([str(arg) for arg in command], cwd=cwd, text=True,
                                   stdout=sink, stderr=subprocess.STDOUT)
        try:
            code = process.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            process.kill()
            print(f'--- {log.name} (last 6000 characters) ---\n{log.read_text()[-6000:]}', file=sys.stderr)
            raise
    if code:
        print(f'--- {log.name} (last 6000 characters) ---\n{log.read_text()[-6000:]}', file=sys.stderr)
        raise RuntimeError(f'{log.name}: exit {code}')


def build(output, report, keystore):
    artifacts = prepared(output, report)
    # Icon tree shaking stops the build on a non-constant IconData, and its output is replaced anyway.
    stream(['flutter', 'build', 'apk', '--release', '--no-pub', '--no-tree-shake-icons', '-v',
            '--target-platform', 'android-arm64'],
           RUNNER, output / 'gradle.log', timeout=5400)
    built = RUNNER / 'build/app/outputs/flutter-apk/app-release.apk'
    unsigned = output / 'runner-unaligned.apk'
    aligned = output / 'runner-aligned.apk'
    final = output / 'runner-android.apk'
    swap(built, unsigned, artifacts, artifacts / 'flutter_assets/zapbird_host.json')
    aligned.unlink(missing_ok=True)
    run([build_tool('zipalign'), '-p', '-f', '4', unsigned, aligned], output, output / 'zipalign.log')
    run([build_tool('apksigner'), 'sign', '--ks', keystore, '--ks-pass', 'pass:android',
         '--key-pass', 'pass:android', '--out', final, aligned], output, output / 'apksigner.log')
    run([build_tool('apksigner'), 'verify', final], output, output / 'apksigner-verify.log')
    check_contents(final, artifacts)
    report.update(status='Signed Android runner build passed; device execution unproven',
                  androidBuildProven=True, apkPath=str(final), apkHash=digest(final))


def digest_bytes(data):
    import hashlib
    return hashlib.sha256(data).hexdigest()


def main():
    parser = argparse.ArgumentParser(description='Build the prepared runner as a debug-signed Android APK.')
    parser.add_argument('--output', type=Path, required=True,
                        help='the folder prepare_runner_release.py --platform android wrote')
    parser.add_argument('--keystore', type=Path, default=Path.home() / '.android/debug.keystore')
    parser.add_argument('--bundle', action='store_true',
                        help='build an unsigned app bundle for Google Play instead of the APK')
    args = parser.parse_args()
    output = args.output.resolve()
    path = output / 'report.json'
    report = json.loads(path.read_text())
    if report.get('targetPlatform') != 'android' or 'hostHash' not in report:
        parser.error('Prepare the runner with --platform android and --stage app first')
    if not args.bundle and not args.keystore.is_file():
        parser.error(f'No keystore at {args.keystore}. Build any Flutter app for Android once, or '
                     'pass --keystore.')
    report.pop('error', None)
    report['androidBuildProven'] = False
    try:
        if args.bundle:
            build_bundle(output, report)
        else:
            build(output, report, args.keystore)
    except (OSError, ValueError, RuntimeError, zipfile.BadZipFile, subprocess.TimeoutExpired) as error:
        report.update(status='Android build blocked', androidBuildProven=False, error=str(error))
    path.write_text(json.dumps(report, indent=2) + '\n')
    print(report['status'])
    if 'error' in report:
        print(report['error'])
    return 1 if 'error' in report else 0


if __name__ == '__main__':
    raise SystemExit(main())
