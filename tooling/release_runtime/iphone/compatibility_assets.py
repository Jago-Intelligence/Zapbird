import json
from pathlib import Path
import shutil

from common import digest, run


def prepare_assets(flutter, project, destination, output):
    bundle = output / 'example_assets'
    run([flutter / 'bin/flutter', 'build', 'bundle', '--release', '--no-pub',
         '--target-platform', 'ios', '--asset-dir', bundle], project,
        output / 'assets.log', timeout=300)
    files = list(bundle.rglob('*'))
    for file in files:
        if file.is_symlink():
            raise ValueError('Asset bundle contains a link')
        if not file.is_file():
            continue
        if file.name == 'kernel_blob.bin' or file.suffix in ['.dill', '.bytecode', '.snapshot']:
            raise ValueError('Asset bundle contains compiled app code')
        target = destination / file.relative_to(bundle)
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(file, target)
    font = destination / 'fonts/MaterialIcons-Regular.otf'
    font.parent.mkdir(exist_ok=True)
    shutil.copy2(flutter / 'bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf', font)
    manifest = destination / 'FontManifest.json'
    fonts = json.loads(manifest.read_text())
    if not any(item['family'] == 'MaterialIcons' for item in fonts):
        fonts.append({'family': 'MaterialIcons', 'fonts': [{'asset': 'fonts/MaterialIcons-Regular.otf'}]})
    manifest.write_text(json.dumps(fonts) + '\n')
    return {str(p.relative_to(destination)): digest(p)
            for p in destination.rglob('*') if p.is_file()}
