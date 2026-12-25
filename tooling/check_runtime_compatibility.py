import argparse
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import sys
sys.path.insert(0, str(Path(__file__).resolve().parent / 'runtime_compatibility'))
from container_fix import apply_container_fix

ROOT = Path(__file__).resolve().parent
FIXTURES = ROOT / 'runtime_compatibility'


def run(args, cwd, log):
    result = subprocess.run(args, cwd=cwd, text=True, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, timeout=180)
    log.write_text(result.stdout)
    return result.returncode


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--check-container-fix', action='store_true')
    parser.add_argument('--check-adapter', action='store_true')
    parser.add_argument('--adapter-only', action='store_true')
    options = parser.parse_args()
    options.check_adapter = options.check_adapter or options.adapter_only
    output = options.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='zapbird_compatibility_') as directory:
        project = Path(directory)
        (project / 'lib').mkdir()
        (project / 'test').mkdir()
        shutil.copyfile(FIXTURES / 'pubspec.template', project / 'pubspec.yaml')
        lock = FIXTURES / 'pubspec.lock'
        if lock.exists():
            shutil.copyfile(lock, project / 'pubspec.lock')
        shutil.copyfile(FIXTURES / 'fixtures/counter.dart.fixture', project / 'lib/counter.dart')
        for name in ('control', 'bridge'):
            shutil.copyfile(FIXTURES / f'{name}_test.dart.fixture',
                            project / f'test/{name}_test.dart')
        if options.check_adapter:
            (project / 'lib/adapter').mkdir()
            for source in (FIXTURES / 'adapter').glob('*.dart.fixture'):
                shutil.copyfile(source, project / 'lib/adapter' / source.name.removesuffix('.fixture'))
            shutil.copyfile(FIXTURES / 'adapter_test.dart.fixture', project / 'test/adapter_test.dart')
        stages = {}
        resolve = ['flutter', 'pub', 'get']
        if lock.exists():
            resolve.append('--enforce-lockfile')
        stages['resolve'] = run(resolve, project, output / 'resolve.log')
        if stages['resolve'] == 0:
            shutil.copyfile(project / 'pubspec.lock', output / 'pubspec.lock')
            for name in (('control',) if options.adapter_only else ('control', 'bridge')):
                stages[name] = run(['flutter', 'test', '--no-pub', '--reporter',
                                    'expanded', f'test/{name}_test.dart'],
                                   project, output / f'{name}.log')
        if stages.get('resolve') == 0 and (options.check_container_fix or options.check_adapter):
            apply_container_fix(project)
            stages['patched_resolve'] = run(['flutter', 'pub', 'get'], project,
                                           output / 'patched_resolve.log')
            if stages['patched_resolve'] == 0 and not options.adapter_only:
                stages['patched_bridge'] = run(
                    ['flutter', 'test', '--no-pub', '--reporter', 'expanded',
                     'test/bridge_test.dart'], project, output / 'patched_bridge.log')
        if options.check_adapter and stages.get('patched_resolve') == 0:
            stages['adapter_analysis'] = run(
                ['flutter', 'analyze', '--no-pub', 'lib/adapter', 'test/adapter_test.dart'],
                project, output / 'adapter_analysis.log')
            stages['adapter'] = run(
                ['flutter', 'test', '--no-pub', '--reporter', 'expanded',
                 'test/adapter_test.dart'], project, output / 'adapter.log')
        (output / 'result.json').write_text(json.dumps(stages, indent=2) + '\n')
        print(json.dumps(stages))
        return int(any(code != 0 for code in stages.values()))


if __name__ == '__main__':
    raise SystemExit(main())
