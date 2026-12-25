"""Prepares what compiling the runner host needs from a Flutter source checkout.

The checkout is built from the pinned revision with the engine patches applied.
Those patches are made and recorded by the engine build, which is not part of this
repository. Here they are only checked: the revisions must be the pinned ones, and
the changes must be the recorded ones, named by the hashes in engine_pins.json.
"""
import hashlib
import json
from urllib.parse import urljoin

from common import ROOT, digest, run

PINS = json.loads((ROOT / 'tooling/engine_pins.json').read_text())
FLUTTER_REVISION = PINS['flutterRevision']
DART_REVISION = PINS['dartRevision']


def prepare(source, output, report):
    revision = run(['git', 'rev-parse', 'HEAD'], source, output / 'revision.log').strip()
    if revision != FLUTTER_REVISION:
        raise ValueError('Use the pinned Flutter source revision')
    changes = run(['git', 'diff', '--name-only', 'HEAD'], source,
                  output / 'source-changes.log').splitlines()
    build_path = 'engine/src/build/config/compiler/BUILD.gn'
    flag_path = 'engine/src/flutter/shell/common/switches.cc'
    allowed = ['DEPS', build_path]
    if flag_path in changes:
        # The method patch channel needs one VM flag allowed in release engines.
        marker = json.loads((source / 'engine/src/zapbird-inplace-flag.json').read_text())
        if hashlib.sha256((source / flag_path).read_bytes()).hexdigest() != marker['after']:
            raise ValueError('The engine flag change is not the recorded one')
        allowed.append(flag_path)
        report['engineFlagPatchHash'] = marker['after']
    if any(path not in allowed for path in changes):
        raise ValueError('Flutter source changes beyond recorded build patches are unreviewed')
    run(['git', 'diff', '--binary', 'HEAD', '--', build_path], source, output / 'ios-toolchain.patch')
    build_hash = digest(output / 'ios-toolchain.patch')
    if (output / 'ios-toolchain.patch').stat().st_size and build_hash != PINS['compilerBuildPatchHash']:
        raise ValueError('Compiler warning configuration differs from the recorded patch')
    report['compilerBuildPatchHash'] = build_hash
    run(['git', 'diff', '--binary', 'HEAD', '--', 'DEPS'], source, output / 'dependency-filter.patch')
    filter_hash = digest(output / 'dependency-filter.patch')
    if (output / 'dependency-filter.patch').stat().st_size and filter_hash != PINS['dependencyFilterHash']:
        raise ValueError('Dependency filtering differs from the recorded build patch')
    dart = source / 'engine/src/flutter/third_party/dart'
    actual = run(['git', 'rev-parse', 'HEAD'], dart, output / 'dart-revision.log').strip()
    if actual != DART_REVISION:
        raise ValueError('Flutter and interpreter Dart revisions must match')
    marker = dart / 'zapbird-native-channel.json'
    if marker.is_file():
        # The method patch channel: exactly the recorded files, as recorded.
        record = json.loads(marker.read_text())
        names = run(['git', 'diff', '--name-only', 'HEAD'], dart, output / 'dart-source.diff').split()
        if sorted(names) != sorted(record['after']) or any(
                hashlib.sha256((dart / name).read_bytes()).hexdigest() != value
                for name, value in record['after'].items()):
            raise ValueError('The Dart source changes are not the recorded method patch channel')
        report['nativeChannelPatch'] = {'files': record['after'], 'fragment': record['fragment']}
    else:
        run(['git', 'diff', '--exit-code', 'HEAD'], dart, output / 'dart-source.diff')
    report.update(flutterRevision=revision, dartRevision=actual, dependencyFilterHash=filter_hash)
    packages = ROOT / '.dart_tool/package_config.json'
    config = json.loads(packages.read_text())
    for package in config['packages']:
        package['rootUri'] = urljoin(packages.as_uri(), package['rootUri'])
        if package['name'] == 'flutter':
            package['rootUri'] = (source / 'packages/flutter').as_uri() + '/'
    config['packages'] = [p for p in config['packages'] if p['name'] != 'dynamic_modules']
    config['packages'].append({'name': 'dynamic_modules', 'rootUri':
                              (dart / 'pkg/dynamic_modules').as_uri() + '/',
                              'packageUri': 'lib/', 'languageVersion': '3.11'})
    (output / 'packages.json').write_text(json.dumps(config, indent=2) + '\n')
    report['packageConfigHash'] = digest(output / 'packages.json')
    report['workspaceLockHash'] = digest(ROOT / 'pubspec.lock')
    sources = output / 'sources'
    sources.mkdir(exist_ok=True)
    return sources
