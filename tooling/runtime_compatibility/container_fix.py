import json
from pathlib import Path
import shutil
from urllib.parse import unquote, urlparse


def apply_container_fix(project):
    config_path = project / '.dart_tool/package_config.json'
    config = json.loads(config_path.read_text())
    package = next(item for item in config['packages'] if item['name'] == 'flutter_eval')
    uri = urlparse(package['rootUri'])
    source = Path(unquote(uri.path))
    if not uri.scheme:
        source = config_path.parent / source
    target = project / 'vendor/flutter_eval'
    shutil.copytree(source, target, ignore=shutil.ignore_patterns('.git', 'build', '.dart_tool'))
    path = target / 'lib/src/widgets/container.dart'
    text = path.read_text()
    marker = 'class $Container implements Container, $Instance {'
    if text.count(marker) != 1 or 'get isAntiAlias' in text:
        raise ValueError('Unexpected upstream Container implementation')
    path.write_text(text.replace(marker, marker + '\n  @override\n  bool get isAntiAlias => $value.isAntiAlias;\n'))
    with (project / 'pubspec.yaml').open('a') as file:
        file.write('\ndependency_overrides:\n  flutter_eval:\n    path: ' +
                   json.dumps(str(target)) + '\n')
