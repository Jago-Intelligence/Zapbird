import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
for name in ('flutter_eval', 'dart_eval'):
    directory = ROOT / 'third_party' / name
    record = json.loads((directory / 'UPSTREAM.json').read_text())
    actual = {str(path.relative_to(directory)): hashlib.sha256(path.read_bytes()).hexdigest()
              for path in (directory / 'lib').rglob('*') if path.is_file()}
    actual['LICENSE'] = hashlib.sha256((directory / 'LICENSE').read_bytes()).hexdigest()
    if actual != record['files']:
        raise SystemExit(f'Vendored {name} changed; review provenance and patch inventory')
print('Vendored sources and licenses match the reviewed inventory.')
