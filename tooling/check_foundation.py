from pathlib import Path
import os
import re

ROOT = Path(__file__).resolve().parents[1]
EXCLUDED = {'.git', '.dart_tool', 'build', 'node_modules', '__pycache__', 'experiments', 'supabase', 'Pods', '.symlinks'}
REQUIRED = (
    'pubspec.yaml', 'analysis_options.yaml',
    '.github/workflows/foundation.yml',
)
errors = []
for name in REQUIRED:
    if not (ROOT / name).is_file():
        errors.append(f'Missing: {name}')
for directory, folders, names in os.walk(ROOT):
    folders[:] = sorted(name for name in folders if name not in EXCLUDED)
    for name in sorted(names):
        path = Path(directory) / name
        if path.suffix not in {'.md', '.py', '.yml'}:
            continue
        text = path.read_text(encoding='utf-8')
        if not text.endswith('\n'):
            errors.append(f'Missing final newline: {path.relative_to(ROOT)}')
        if path.suffix != '.md':
            continue
        for target in re.findall(r'\[[^\]]*\]\(([^)]+)\)', text):
            if '://' in target or target.startswith('#'):
                continue
            resolved = (path.parent / target.split('#')[0]).resolve()
            if resolved.is_relative_to(ROOT / 'experiments') or not resolved.exists():
                errors.append(f'Unavailable repository link: {path.relative_to(ROOT)} -> {target}')
if errors:
    raise SystemExit('\n'.join(errors))
print('Foundation files and available documentation links verified.')
