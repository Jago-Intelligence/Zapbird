import hashlib
import json
from pathlib import Path
import re
from urllib.parse import unquote, urlparse

CATALOG = Path(__file__).with_name('bundled_packages.json')
SECTIONS = ('extendable', 'can-be-overridden', 'callable')


def entries():
    return json.loads(CATALOG.read_text())['packages']


def names():
    return [entry['name'] for entry in entries()]


# A library that imports these only works in a browser, and listing it makes the
# host compiler load it for the phone, where it fails.
_WEB_LIBRARIES = re.compile(r'^dart:(?:html|js|js_interop|js_util|js_interop_unsafe|ui_web|svg|indexed_db|web_audio|web_gl|web_sql)$')
_DIRECTIVE = re.compile(r"""(?m)^\s*(?:import|export)\s+(['"])(.+?)\1""")


# Answers already worked out for a package configuration, so each file is read once.
_MEMOS = {}


def _package_roots(package_config):
    roots = {}
    for entry in json.loads(package_config.read_text())['packages']:
        roots[entry['name']] = Path(unquote(urlparse(entry['rootUri']).path)) / entry.get('packageUri', 'lib/')
    return roots


def _imports_web(roots, package, relative, memo=None):
    """Whether a library needs a browser, by what it imports unconditionally.

    Only the first URI of an import counts. An import that switches on
    `dart.library.js_interop` keeps its non-web choice first, and that is the one a
    phone compiles. The check follows imports into the package's own files and into
    other packages, so a top-level library that reaches a browser-only file through
    `src/` or through a `_web` package is found, while one that only takes a plain
    settings class from a `_web` package is not.

    Each file is decided once and remembered in [memo]. A file that is reached again
    while it is still being checked (an import cycle) adds nothing new.
    """
    memo = {} if memo is None else memo
    key = (package, relative)
    if key in memo:
        return memo[key]
    memo[key] = False  # Being checked: a cycle back to it finds nothing new.
    root = roots.get(package)
    file = None if root is None else root / relative
    result = False
    if file is not None and file.is_file():
        for _, uri in _DIRECTIVE.findall(file.read_text()):
            if uri.startswith('dart:'):
                found = bool(_WEB_LIBRARIES.match(uri))
            elif uri.startswith('package:'):
                other, _, rest = uri[len('package:'):].partition('/')
                found = other in ('web', 'js', 'flutter_web_plugins') or \
                    _imports_web(roots, other, rest, memo)
            elif '://' not in uri:
                target = (file.parent / uri).resolve()
                try:
                    found = _imports_web(roots, package, target.relative_to(root.resolve()).as_posix(), memo)
                except ValueError:
                    found = False
            else:
                found = False
            if found:
                result = True
                break
    memo[key] = result
    return result


def libraries(package_config, name, scope='main'):
    """A package's libraries as package: URIs.

    `main` is the package's own library, which is how most packages are used.
    `public` is every top-level library in `lib/` that works outside a browser: the
    ones a package documents for its users, such as `url_launcher_string.dart`.
    A list names the libraries to use.
    `all` is every library, `src/` included, that works outside a browser, for packages (Riverpod) whose public
    API returns types that are not exported.
    Packages with web-only libraries (GetX) stay on `main` or `public`, since
    listing a web-only library makes the host compiler load it. Part files are not
    libraries.
    """
    if not isinstance(scope, list) and scope not in ('main', 'public', 'all'):
        raise ValueError(f'Unknown library scope for {name}: {scope}')
    matches = [p for p in json.loads(package_config.read_text())['packages'] if p['name'] == name]
    if len(matches) != 1:
        raise ValueError(f'Bundled package is not resolved in the workspace: {name}')
    root = Path(unquote(urlparse(matches[0]['rootUri']).path)) / matches[0].get('packageUri', 'lib/')
    if isinstance(scope, list):
        # Packages whose usual import is not named after the package, such as
        # pointycastle/export.dart, say which libraries to use.
        for item in scope:
            if not (root / item).is_file():
                raise ValueError(f'Bundled library does not exist: {name}/{item}')
        return [f'package:{name}/{item}' for item in scope], matches[0]['rootUri']
    if scope == 'main':
        if not (root / f'{name}.dart').exists():
            raise ValueError(f'Bundled package has no main library: {name}')
        return [f'package:{name}/{name}.dart'], matches[0]['rootUri']
    roots = _package_roots(package_config)
    memo = _MEMOS.setdefault(str(package_config), {})
    found = []
    pattern = '*.dart' if scope == 'public' else '**/*.dart'
    for file in sorted(root.glob(pattern) if scope == 'public' else root.rglob('*.dart')):
        if re.search(r'(?m)^part of\b', file.read_text()[:4000]):
            continue
        relative = file.relative_to(root).as_posix()
        if _imports_web(roots, name, relative, memo):
            continue
        found.append(f'package:{name}/{relative}')
    if not found:
        raise ValueError(f'Bundled package has no libraries: {name}')
    return found, matches[0]['rootUri']


# Test frameworks and Flutter's own packages. Bundled packages import them, so they
# end up in the host, but nothing a project compiles should call into them.
SKIPPED = {'flutter', 'flutter_test', 'flutter_driver', 'integration_test', 'flutter_web_plugins',
           'sky_engine', 'dynamic_modules', 'test', 'test_api', 'test_core', 'matcher', 'coverage',
           'vm_service', 'leak_tracker', 'leak_tracker_flutter_testing', 'leak_tracker_testing'}


# Libraries named for the browser. Their imports are not always visible in the file.
_BROWSER_NAME = re.compile(r'(^|_)(web|html|js|browser|wasm)\.dart$')

# Platform implementations that are not for iOS. A federated plugin depends on all
# of them, but only the iOS one is compiled into the app, and the others do not load.
_OTHER_PLATFORMS = ('_web', '_html', '_windows', '_linux', '_macos', '_android')


def transitive_libraries(host_kernel, package_config, listed):
    """The libraries of the other packages that bundling pulled into the host.

    A project's own packages (an HTTP helper, a map widget) are compiled with the
    project and may call these. They are in the host now, so the interface must list
    them or the validator refuses the call. Every top-level library that works
    outside a browser is listed, since a package may import any of them.
    """
    present = set(re.findall(rb'package:([a-z0-9_]+)/', host_kernel.read_bytes()))
    packages = {p['name']: p for p in json.loads(package_config.read_text())['packages']}
    found = []
    for raw in sorted(present):
        name = raw.decode()
        if name in SKIPPED or name in listed or name not in packages:
            continue
        if name in ('web', 'js') or name.endswith(_OTHER_PLATFORMS):
            continue
        # Every library a package offers its users, not only the one named after
        # it, since a project's own packages may import any of them.
        try:
            found += libraries(package_config, name, 'public')[0]
        except ValueError:
            continue
    found = [uri for uri in found if not _BROWSER_NAME.search(uri.rsplit('/', 1)[-1])]
    return found


def host_imports(package_config):
    """Dart imports that keep each bundled package's main library in the host."""
    lines = []
    for entry in entries():
        name = entry['name']
        scope = entry.get('imports') or entry.get('import') or 'main'
        # A package that has no library named after it says which ones to import.
        found, _ = libraries(package_config, name, scope)
        for index, uri in enumerate(found):
            lines.append(f"import '{uri}' as bundled_{name}_{index};")
    return '\n'.join(lines) + '\n'


def extend_interface(text, package_config, extra=()):
    """Adds every bundled library to each section of the dynamic interface."""
    wanted = []
    for entry in entries():
        wanted += libraries(package_config, entry['name'], entry.get('libraries', 'main'))[0]
    wanted += list(extra)
    existing = set(re.findall(r"library: '([^']+)'", text))
    wanted = [e for i, e in enumerate(wanted) if e not in existing and e not in wanted[:i]]
    # Members of private classes cannot be reached through their library, so a
    # package can name the classes it needs (dio's request options, for one).
    classes = []
    for entry in entries():
        for item in entry.get('callable', []):
            classes.append(f"  - library: '{item['library']}'\n    class: '{item['class']}'\n")
    out = ''
    for block in re.split(r'(?m)^(?=\S+:\s*$)', text):
        if not block.strip():
            continue
        header = block.split(':', 1)[0].strip()
        out += block.rstrip('\n') + '\n'
        if header in SECTIONS:
            out += ''.join(f"  - library: '{e}'\n" for e in wanted)
        if header == 'callable':
            out += ''.join(classes)
    return out


def report(package_config):
    """The bundled versions, taken from where the workspace resolved each package."""
    result = {}
    for entry in entries():
        name = entry['name']
        found, root = libraries(package_config, name, entry.get('libraries', 'main'))
        version = re.search(rf'{re.escape(name)}-([^/]+)/?$', unquote(urlparse(root).path))
        result[name] = {'kind': entry.get('kind', 'dart'),
                        'version': version.group(1) if version else 'workspace',
                        'libraries': len(found),
                        'interfaceHash': hashlib.sha256('\n'.join(found).encode()).hexdigest()}
    return result
