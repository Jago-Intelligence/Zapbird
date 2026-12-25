from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]


def run(args, directory=ROOT):
    subprocess.run(args, cwd=directory, check=True)


tracked = subprocess.check_output(
    ['git', 'ls-files', '--', 'experiments'], cwd=ROOT, text=True)
if tracked.strip():
    raise SystemExit('Local experiments must not be tracked')
run(['python3', 'tooling/check_foundation.py'])
run(['python3', 'tooling/check_vendor.py'])
run(['flutter', 'pub', 'get', '--enforce-lockfile'])
run(['python3', 'tooling/check_dependencies.py'])
run(['dart', 'run', 'packages/zapbird_server/tool/runner_plugins.dart', '--check'])
run(['python3', 'tooling/generate_runner_packages.py', '--check'])
run(['python3', '-m', 'unittest', 'tooling/test_bundled_packages.py'])
run(['dart', 'format', '--output=none', '--set-exit-if-changed', 'packages', 'apps/runner/lib', 'apps/runner/test', 'tooling/compatibility'])
run(['flutter', 'analyze', '--no-pub', '--fatal-infos'])
for package in ('zapbird_cli', 'zapbird_protocol', 'zapbird_runtime', 'zapbird_transport', 'zapbird_server'):
    run(['dart', 'test', '--reporter', 'expanded'], ROOT / 'packages' / package)

run(['flutter', 'test', '--no-pub'], ROOT / 'apps/runner')

run(['python3', 'tooling/generate_application_bindings.py', '--check'])
run(['dart', 'run', 'tooling/compatibility/widget_coverage.dart', '--check'])
run(['flutter', 'test', '--no-pub'], ROOT / 'packages/zapbird_flutter_adapter')

