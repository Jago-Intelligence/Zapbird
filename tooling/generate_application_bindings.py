import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
TARGET = ROOT / 'packages/zapbird_runtime/lib/src/application/bindings.json'
parser = argparse.ArgumentParser()
parser.add_argument('--check', action='store_true')
options = parser.parse_args()
with tempfile.TemporaryDirectory(prefix='zapbird_bindings_') as directory:
    output = Path(directory) / 'bindings.json'
    subprocess.run(['flutter', 'test', '--no-pub', 'tool/generate_bindings.dart'],
        cwd=ROOT / 'packages/zapbird_flutter_adapter', check=True,
        env={**os.environ, 'ZAPBIRD_BINDINGS_OUTPUT': str(output)})
    generated = json.loads(output.read_text())
    if options.check:
        if generated != json.loads(TARGET.read_text()):
            raise SystemExit('Application bindings changed; review the runtime profile')
    else:
        TARGET.write_text(json.dumps(generated, separators=(',', ':')) + '\n')
