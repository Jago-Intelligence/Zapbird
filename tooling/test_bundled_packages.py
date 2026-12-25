"""Tests for the bundled package catalog tooling.

    python3 -m unittest tooling/test_bundled_packages.py
"""
import json
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent / 'release_runtime/iphone'))
import bundled_packages as bundled  # noqa: E402


class Workspace:
    """A throwaway package configuration with a few packages in it."""

    def __init__(self, files):
        self.directory = tempfile.TemporaryDirectory()
        self.root = Path(self.directory.name)
        packages = []
        for package, contents in files.items():
            for relative, text in contents.items():
                target = self.root / package / 'lib' / relative
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_text(text)
            (self.root / package / 'lib').mkdir(parents=True, exist_ok=True)
            packages.append({'name': package, 'rootUri': (self.root / package).as_uri() + '/',
                             'packageUri': 'lib/'})
        self.config = self.root / 'packages.json'
        self.config.write_text(json.dumps({'configVersion': 2, 'packages': packages}))

    def close(self):
        self.directory.cleanup()


class LibraryScopes(unittest.TestCase):
    def setUp(self):
        self.workspace = Workspace({
            'tool': {
                'tool.dart': "export 'src/core.dart';\n",
                'extra.dart': "import 'src/core.dart';\n",
                'src/core.dart': 'class Core {}\n',
                'web_only.dart': "import 'dart:js_interop';\n",
                'reaches_web.dart': "import 'src/browser.dart';\n",
                'src/browser.dart': "import 'dart:html';\n",
                'switches.dart': "import 'src/stub.dart'\n    if (dart.library.js_interop) 'src/browser.dart';\n",
                'src/stub.dart': 'class Stub {}\n',
                'part_file.dart': "part of 'tool.dart';\n",
                'uses_web_package.dart': "import 'package:web/web.dart';\n",
                'takes_settings.dart': "import 'package:tool_web/settings.dart';\n",
            },
            'tool_web': {'settings.dart': 'class Settings {}\n', 'tool_web.dart': "import 'dart:js_interop';\n"},
        })
        self.addCleanup(self.workspace.close)

    def libraries(self, scope):
        return {uri.split('/', 1)[1] for uri in bundled.libraries(self.workspace.config, 'tool', scope)[0]}

    def test_main_is_the_package_library(self):
        self.assertEqual(self.libraries('main'), {'tool.dart'})

    def test_public_skips_src_and_browser_libraries(self):
        found = self.libraries('public')
        self.assertIn('tool.dart', found)
        self.assertIn('extra.dart', found)
        self.assertNotIn('src/core.dart', found)
        self.assertNotIn('web_only.dart', found)
        self.assertNotIn('reaches_web.dart', found)
        self.assertNotIn('uses_web_package.dart', found)
        self.assertNotIn('part_file.dart', found)

    def test_a_conditional_import_keeps_its_non_web_choice(self):
        self.assertIn('switches.dart', self.libraries('public'))

    def test_importing_a_plain_file_from_a_web_package_is_not_web(self):
        self.assertIn('takes_settings.dart', self.libraries('public'))

    def test_all_includes_src_but_not_browser_libraries(self):
        found = self.libraries('all')
        self.assertIn('src/core.dart', found)
        self.assertNotIn('src/browser.dart', found)
        self.assertNotIn('web_only.dart', found)

    def test_a_list_names_the_libraries(self):
        self.assertEqual(self.libraries(['extra.dart']), {'extra.dart'})

    def test_a_listed_library_must_exist(self):
        with self.assertRaises(ValueError):
            self.libraries(['missing.dart'])

    def test_an_unknown_scope_is_refused(self):
        with self.assertRaises(ValueError):
            self.libraries('everything')

    def test_an_unresolved_package_is_refused(self):
        with self.assertRaises(ValueError):
            bundled.libraries(self.workspace.config, 'nothing', 'main')


class Interface(unittest.TestCase):
    def test_libraries_are_added_to_every_section_once(self):
        workspace = Workspace({'tool': {'tool.dart': ''}})
        self.addCleanup(workspace.close)
        original = bundled.entries
        bundled.entries = lambda: [{'name': 'tool', 'kind': 'dart'}]
        self.addCleanup(lambda: setattr(bundled, 'entries', original))
        text = "callable:\n  - library: 'dart:core'\nextendable:\n  - library: 'dart:core'\nother:\n  - library: 'x'\n"
        result = bundled.extend_interface(text, workspace.config, ['package:extra/extra.dart'])
        self.assertEqual(result.count("package:tool/tool.dart"), 2)
        self.assertEqual(result.count("package:extra/extra.dart"), 2)
        self.assertIn("other:\n  - library: 'x'\n", result)
        # Running it again over its own output adds nothing.
        self.assertEqual(bundled.extend_interface(result, workspace.config), result)


class PrivateClasses(unittest.TestCase):
    def test_a_package_can_name_private_classes_it_needs(self):
        workspace = Workspace({'tool': {'tool.dart': ''}})
        self.addCleanup(workspace.close)
        original = bundled.entries
        bundled.entries = lambda: [{
            'name': 'tool', 'kind': 'dart',
            'callable': [{'library': 'package:tool/src/options.dart', 'class': '_Config'}],
        }]
        self.addCleanup(lambda: setattr(bundled, 'entries', original))
        result = bundled.extend_interface("callable:\n  - library: 'dart:core'\nextendable:\n  - library: 'dart:core'\n", workspace.config)
        callable_section, extendable = result.split('extendable:')
        self.assertIn("  - library: 'package:tool/src/options.dart'\n    class: '_Config'\n", callable_section)
        self.assertNotIn('_Config', extendable)


class ImportsFromTheCatalog(unittest.TestCase):
    def test_a_package_without_its_own_library_names_what_to_import(self):
        workspace = Workspace({'odd': {'export.dart': '', 'api.dart': ''}})
        self.addCleanup(workspace.close)
        original = bundled.entries
        bundled.entries = lambda: [{'name': 'odd', 'kind': 'dart', 'import': ['export.dart', 'api.dart'],
                                    'libraries': 'all'}]
        self.addCleanup(lambda: setattr(bundled, 'entries', original))
        imports = bundled.host_imports(workspace.config)
        self.assertIn("import 'package:odd/export.dart'", imports)
        self.assertIn("import 'package:odd/api.dart'", imports)


class Catalog(unittest.TestCase):
    def test_every_entry_has_a_kind(self):
        for entry in bundled.entries():
            self.assertIn(entry.get('kind'), ('native', 'dart'), entry['name'])

    def test_names_are_unique(self):
        names = bundled.names()
        self.assertEqual(len(names), len(set(names)))

    def test_scopes_are_known(self):
        for entry in bundled.entries():
            scope = entry.get('libraries', 'main')
            self.assertTrue(isinstance(scope, list) or scope in ('main', 'public', 'all'), entry['name'])


if __name__ == '__main__':
    unittest.main()
