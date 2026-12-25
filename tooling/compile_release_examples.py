import argparse
import hashlib
import json
from pathlib import Path
import subprocess
from urllib.parse import unquote, urlparse

from common import ROOT, digest, run

EXAMPLES = ['native_preview']


def source_hash(project):
    files = sorted((project / 'lib').rglob('*.dart')) + [project / 'pubspec.yaml']
    values = [(str(p.relative_to(project)), digest(p)) for p in files]
    return hashlib.sha256(json.dumps(values).encode()).hexdigest()


def compile_example(project, host, output, report):
    project = project.resolve()
    name = project.name
    target = output / name
    target.mkdir(exist_ok=True)
    payload = target / f'{name}.bytecode'
    payload.unlink(missing_ok=True)
    before = source_hash(project)
    wrapper = target / 'entry.dart'
    packages = json.loads((host / 'packages.json').read_text())['packages']
    matches = [p for p in packages if Path(unquote(urlparse(p['rootUri']).path)).resolve() == project]
    if len(matches) != 1:
        raise ValueError(f'Project must be resolved in the host package configuration: {project}')
    entry = f"package:{matches[0]['name']}/main.dart"
    wrapper.write_text(
        f"import '{entry}' as application;\n\n"
        "@pragma('dyn-module:entry-point')\n"
        "Future<Object?> dynamicModuleEntrypoint() async {\n"
        "  await Future<void>.sync(application.main);\n"
        "  return 'zapbird:application-started';\n}\n")
    tools = Path(report['paths']['dartBuild'])
    engine = Path(report['paths']['engineBuild'])
    result = {'project': str(project), 'sourceHashBefore': before, 'deviceTested': False,
              'status': 'not compiled', 'log': str(target / 'compile.log')}
    try:
        run([tools / 'dartaotruntime_product', '--disable-dart-dev',
             tools / 'gen/dart2bytecode.dart.snapshot', '--target', 'flutter',
             '--packages', host / 'packages.json', '-Ddart.vm.profile=false',
             '-Ddart.vm.product=true', '--platform',
             engine / 'flutter_patched_sdk/platform_strong.dill', '--import-dill',
             host / 'host-no-aot.dill', '--validate',
             (host / 'sources/dynamic_interface.yaml').as_uri(), '--output', payload,
             wrapper.as_uri()], target, target / 'compile.log', timeout=300)
        result.update(status='compiled; device execution unproven', payload=str(payload),
                      payloadHash=digest(payload), size=payload.stat().st_size)
        if payload.stat().st_size > 8 * 1024 * 1024:
            raise ValueError('Payload exceeds the prototype import limit')
    except (OSError, ValueError, RuntimeError, subprocess.TimeoutExpired) as error:
        diagnostics = (target / 'compile.log').read_text() if (target / 'compile.log').exists() else ''
        messages = [line.split('Error:', 1)[1].strip() for line in diagnostics.splitlines() if 'Error:' in line]
        result.update(status='blocked', error=str(error), diagnosticCount=len(messages),
                      diagnostics=sorted(set(messages)))
        payload.unlink(missing_ok=True)
    result['sourceHashAfter'] = source_hash(project)
    if result['sourceHashAfter'] != before:
        payload.unlink(missing_ok=True)
        raise RuntimeError(f'Project source changed during compilation: {project}')
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--host-output', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--project', action='append', type=Path)
    args = parser.parse_args()
    host, output = args.host_output.resolve(), args.output.resolve()
    report = json.loads((host / 'report.json').read_text())
    if not report.get('applicationCompatibilityProfile'):
        parser.error('Prepare a host with --compatibility first')
    project = Path(report['paths']['project'])
    for protected in [ROOT, host, project, *map(Path, report['paths'].values())]:
        if output.is_relative_to(protected) or protected.is_relative_to(output):
            parser.error('Keep payload output separate from source, host and build folders')
    binary = project / 'artifacts/App.framework/App'
    original = digest(binary)
    if original != report['hostHashAfterPayload']:
        parser.error('Prepared host has changed')
    if digest(host / 'packages.json') != report['packageConfigHash']:
        parser.error('Host package configuration has changed')
    for artifact, expected in report['compilerArtifacts'].items():
        if digest(Path(artifact)) != expected:
            parser.error(f'Pinned compiler artifact changed: {artifact}')
    if digest(host / 'sources/dynamic_interface.yaml') != report['dynamicInterfaceHash']:
        parser.error('Dynamic interface has changed; rebuild the host')
    if digest(host / 'host-no-aot.dill') != report['hostImportHash']:
        parser.error('Host import library has changed')
    output.mkdir(parents=True, exist_ok=True)
    projects = args.project or [ROOT / 'examples' / name for name in EXAMPLES]
    results = []
    for selected in projects:
        try:
            results.append(compile_example(selected.resolve(), host, output, report))
        except (OSError, ValueError, RuntimeError) as error:
            results.append({'project': str(selected.resolve()), 'status': 'blocked',
                            'error': str(error), 'deviceTested': False})
    unchanged = digest(binary) == original
    matrix = {'hostHash': original, 'hostUnchanged': unchanged, 'deviceTested': False,
              'results': results, 'assetDeliveryProven': False, 'nativePluginsProven': False}
    (output / 'report.json').write_text(json.dumps(matrix, indent=2) + '\n')
    for item in results:
        print(f"{Path(item['project']).name}: {item['status']}")
    return 0 if unchanged and all(r['status'].startswith('compiled') for r in results) else 1


if __name__ == '__main__':
    raise SystemExit(main())
