"""Writes docs/compatibility/runner-packages.md and checks that the runner is consistent.

The runner can only run packages whose native code is built into it, and a few
pure-Dart packages that cannot pass the downloaded-code checks. The catalog is
tooling/release_runtime/iphone/bundled_packages.json. This script keeps three
things in step with it: the runner's dependencies, the permission texts the App
Store requires, and the list of packages shown to developers.

    python3 tooling/generate_runner_packages.py          rewrite the document
    python3 tooling/generate_runner_packages.py --check  fail if anything is out of step
"""
import json
from pathlib import Path
import plistlib
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / 'tooling/release_runtime/iphone/bundled_packages.json'
DOCUMENT = ROOT / 'docs/compatibility/runner-packages.md'
PODFILE = ROOT / 'apps/runner/ios/Podfile'
INFO = ROOT / 'apps/runner/ios/Runner/Info.plist'

# What each package is for, in a few words. Every catalog entry needs one.
PURPOSE = {
    'flutter_inappwebview': 'Full web views with JavaScript bridges and cookies',
    'app_settings': "Open the phone's settings screens",
    'flutter_keyboard_visibility': 'Know when the keyboard shows or hides',
    'quick_actions': 'Home screen quick actions',
    'flutter_timezone': "The phone's time zone, for scheduled notifications",
    'firebase_analytics': 'Firebase Analytics events',
    'firebase_crashlytics': 'Firebase crash reports (no symbol upload)',
    'firebase_messaging': 'Firebase push messages (needs a paid developer account)',
    'geocoding': 'Addresses and coordinates',
    'location': 'Device location',
    'photo_manager': 'Browse the photo library',
    'flutter_stripe': 'Stripe payments (publishable key)',
    'razorpay_flutter': 'Razorpay checkout',
    'sentry_flutter': 'Sentry error reports (DSN)',
    'onesignal_flutter': 'OneSignal push messages (needs a paid developer account)',
    'nfc_manager': 'Read NFC tags (needs a paid developer account)',
    'google_maps_flutter': 'Google Maps (API key sent by the project)',
    'google_mobile_ads': 'Google ads (test ads only)',
    'drift': 'Typed SQL database',
    'drift_flutter': 'Drift setup for Flutter',
    'app_links': 'Links that open the runner (zapbird://)',
    'youtube_player_iframe': 'YouTube videos',

    'pdfx': 'Show PDF files',
    'printing': 'Print, preview and share PDFs',
    'open_filex': 'Open a file in another app',
    'image_cropper': 'Crop photos',
    'flutter_image_compress': 'Shrink photos',
    'gal': 'Save photos and videos to the library',
    'video_thumbnail': 'Pictures from video frames',
    'just_audio': 'Play music and streams',
    'record': 'Record audio',
    'speech_to_text': 'Turn speech into text',
    'flutter_tts': 'Speak text aloud',
    'battery_plus': 'Battery level and state',
    'network_info_plus': 'Wi-Fi name and address',
    'flutter_contacts': 'Read contacts',
    'flutter_blue_plus': 'Bluetooth Low Energy',
    'screen_brightness': 'Screen brightness',
    'in_app_review': 'Ask for an App Store review',
    'vibration': 'Vibrate the device',
    'firebase_remote_config': 'Firebase Remote Config',
    'cloud_functions': 'Firebase Cloud Functions',
    'firebase_database': 'Firebase Realtime Database',
    'sign_in_with_apple': 'Sign in with Apple (needs a paid developer account)',
    'flutter_appauth': 'OAuth and OpenID sign-in, such as Google, through the system browser',
    'flutter_web_auth_2': 'Sign in on a web page and return to the app',
    'pdf': 'Make PDF files',
    'csv': 'Read and write CSV',
    'xml': 'Read and write XML',
    'chewie': 'Video player controls',
    'cupertino_icons': 'iOS style icons',
    'socket_io_client': 'Socket.IO client',
    'flutter_dotenv': 'Settings from .env text',
    'infinite_scroll_pagination': 'Endless lists',
    'easy_refresh': 'Pull to refresh',
    'flutter_widget_from_html_core': 'Show HTML',
    'dartz': 'Functional types',
    'fpdart': 'Functional types',

    'flutter_secure_storage': 'Keychain storage for secrets and tokens',
    'firebase_core': 'Firebase setup',
    'firebase_auth': 'Firebase sign-in',
    'cloud_firestore': 'Firestore database',
    'firebase_storage': 'Firebase file storage',
    'path_provider': 'App folders: documents, cache, temporary',
    'shared_preferences': 'Small saved settings',
    'sqflite': 'SQLite database',
    'file_picker': 'Choose files',
    'package_info_plus': 'App name and version',
    'device_info_plus': 'Device model and system version',
    'connectivity_plus': 'Network connection state',
    'url_launcher': 'Open links, phone, mail and messages',
    'share_plus': 'The share sheet',
    'permission_handler': 'Ask for and check permissions',
    'image_picker': 'Choose or take photos and videos',
    'camera': 'Live camera, photos and video',
    'audioplayers': 'Play sounds and music',
    'video_player': 'Play video',
    'webview_flutter': 'Show web pages inside the app',
    'geolocator': 'Device location',
    'sensors_plus': 'Accelerometer, gyroscope, magnetometer',
    'local_auth': 'Face ID, Touch ID and passcode checks',
    'flutter_local_notifications': 'Notifications created on the device',
    'wakelock_plus': 'Keep the screen on',
    'mobile_scanner': 'Scan QR codes and barcodes',
    'provider': 'State management',
    'bloc': 'State management',
    'flutter_bloc': 'State management',
    'riverpod': 'State management',
    'flutter_riverpod': 'State management',
    'hooks_riverpod': 'State management with hooks',
    'get': 'State, routes and dependency injection',
    'get_storage': 'Small saved settings for GetX apps',
    'http': 'HTTP requests',
    'dio': 'HTTP requests with interceptors',
    'supabase': 'Supabase client',
    'supabase_flutter': 'Supabase for Flutter',
    'pointycastle': 'Cryptography primitives (used by encrypt and JWT packages)',
    'cached_network_image': 'Images from the network, cached',
    'fl_chart': 'Charts',
    'flutter_animate': 'Animations',
    'flutter_svg': 'SVG images',
    'flutter_map': 'Maps from tile servers',
    'latlong2': 'Map coordinates',
    'smooth_page_indicator': 'Page indicators',
    'logger': 'Logging',
    'photo_view': 'Zoomable images',
    'jwt_decoder': 'Read JWT tokens',
    'mobx': 'State management',
    'flutter_mobx': 'State management widgets for MobX',
    'shimmer': 'Loading placeholders',
    'flutter_slidable': 'Swipe actions on list items',
    'flutter_staggered_grid_view': 'Staggered and masonry grids',
    'lottie': 'Lottie animations',
    'flutter_hooks': 'Hooks for widgets',
    'google_fonts': 'Google Fonts',
    'intl': 'Dates, numbers and translations',
    'flutter_localizations': 'Built-in translations for Material and Cupertino',
}

# Why a pure-Dart package is built in instead of compiled with the project.
REASON = 'Uses dynamic calls or private framework APIs, which a downloaded project may not'

# Text or settings a package needs in Info.plist, and the entitlements it needs in the
# paid-account file. A package in the catalog without them builds, then fails or is
# rejected, so each is checked.
PACKAGE_PLIST = {
    'nfc_manager': ['NFCReaderUsageDescription'],
    'google_mobile_ads': ['GADApplicationIdentifier'],
    'app_links': ['CFBundleURLTypes'],
}
PACKAGE_ENTITLEMENTS = {
    'sign_in_with_apple': 'com.apple.developer.applesignin',
    'firebase_messaging': 'aps-environment',
    'onesignal_flutter': 'aps-environment',
    'nfc_manager': 'com.apple.developer.nfc.readersession.formats',
}
ENTITLEMENTS = ROOT / 'apps/runner/ios/Runner/RunnerPaid.entitlements'

# The usage text each enabled permission needs in Info.plist, or None when it needs none.
USAGE_KEYS = {
    'PERMISSION_CAMERA': ['NSCameraUsageDescription'],
    'PERMISSION_MICROPHONE': ['NSMicrophoneUsageDescription'],
    'PERMISSION_PHOTOS': ['NSPhotoLibraryUsageDescription'],
    'PERMISSION_PHOTOS_ADD_ONLY': ['NSPhotoLibraryAddUsageDescription'],
    'PERMISSION_LOCATION': ['NSLocationWhenInUseUsageDescription'],
    'PERMISSION_LOCATION_WHENINUSE': ['NSLocationWhenInUseUsageDescription'],
    'PERMISSION_LOCATION_ALWAYS': ['NSLocationAlwaysAndWhenInUseUsageDescription'],
    'PERMISSION_SENSORS': ['NSMotionUsageDescription'],
    'PERMISSION_EVENTS': ['NSCalendarsUsageDescription'],
    'PERMISSION_EVENTS_FULL_ACCESS': ['NSCalendarsFullAccessUsageDescription'],
    'PERMISSION_REMINDERS': ['NSRemindersUsageDescription'],
    'PERMISSION_CONTACTS': ['NSContactsUsageDescription'],
    'PERMISSION_SPEECH_RECOGNIZER': ['NSSpeechRecognitionUsageDescription'],
    'PERMISSION_BLUETOOTH': ['NSBluetoothAlwaysUsageDescription'],
    'PERMISSION_MEDIA_LIBRARY': ['NSAppleMusicUsageDescription'],
    'PERMISSION_APP_TRACKING_TRANSPARENCY': ['NSUserTrackingUsageDescription'],
    'PERMISSION_NOTIFICATIONS': [],
    'PERMISSION_CRITICAL_ALERTS': [],
    'PERMISSION_ASSISTANT': [],
}


def catalog():
    return json.loads(CATALOG.read_text())['packages']


def locked_versions():
    text = (ROOT / 'pubspec.lock').read_text()
    return dict(re.findall(
        r'\n  (\w+):\n    dependency: [^\n]*\n    description:\n(?:      [^\n]*\n)+?    source: [^\n]*\n    version: "([^"]+)"',
        text))


def version_of(versions, name):
    """Packages that come with Flutter are not in the lockfile."""
    return versions.get(name, 'Flutter SDK')


def runner_closure():
    """Every package the runner depends on, from the resolved workspace."""
    graph = json.loads((ROOT / '.dart_tool/package_graph.json').read_text())
    packages = {p['name']: p for p in graph['packages']}
    seen, pending = set(), ['zapbird_runner']
    while pending:
        name = pending.pop()
        if name in seen or name not in packages:
            continue
        seen.add(name)
        pending.extend(packages[name]['dependencies'])
    return seen


def permissions():
    """The macros Podfile turns on, and the usage texts Info.plist has."""
    macros = {name: int(value) for name, value in
              re.findall(r"'(PERMISSION_[A-Z_]+)' => ([01])", PODFILE.read_text())}
    info = plistlib.loads(INFO.read_bytes())
    return macros, info


def problems():
    found = []
    versions, closure = locked_versions(), runner_closure()
    names = [entry['name'] for entry in catalog()]
    if len(names) != len(set(names)):
        found.append('A package is listed twice in the catalog')
    for entry in catalog():
        name = entry['name']
        if entry.get('kind') == 'native' and name not in closure:
            found.append(f'{name} has native code, so the runner must depend on it to build '
                         'it in. Add it to apps/runner/pubspec.yaml.')
        if name not in versions and name != 'flutter_localizations':
            found.append(f'{name} is in the catalog but not resolved in the workspace')
        if name not in PURPOSE:
            found.append(f'{name} needs a description in generate_runner_packages.py')
        if entry.get('kind') not in ('native', 'dart'):
            found.append(f'{name} needs kind native or dart')
    macros, info = permissions()
    for macro, enabled in macros.items():
        if macro not in USAGE_KEYS:
            found.append(f'{macro} is not known to this check. Add its Info.plist key.')
        elif enabled:
            for key in USAGE_KEYS[macro]:
                text = info.get(key)
                if not isinstance(text, str) or not text.strip():
                    found.append(f'{macro} is on but Info.plist has no {key}. '
                                 'App Store review rejects that.')
    entitlements = plistlib.loads(ENTITLEMENTS.read_bytes())
    for name in names:
        for key in PACKAGE_PLIST.get(name, []):
            if not info.get(key):
                found.append(f'{name} needs {key} in Info.plist')
        entitlement = PACKAGE_ENTITLEMENTS.get(name)
        if entitlement and entitlement not in entitlements:
            found.append(f'{name} needs {entitlement} in RunnerPaid.entitlements')
    for key in [k for k in info if k.startswith('NS') and k.endswith('UsageDescription')]:
        if not str(info[key]).strip():
            found.append(f'{key} is empty')
    return found


def render():
    versions = locked_versions()
    macros, info = permissions()
    enabled = sorted(name for name, value in macros.items() if value)
    native = [e for e in catalog() if e['kind'] == 'native']
    dart = [e for e in catalog() if e['kind'] == 'dart']
    out = ['# Packages in the release runner', '',
           '<!-- Generated by tooling/generate_runner_packages.py. Do not edit. -->', '',
           'A project run by the bytecode runtime can use these packages. Packages with native '
           'code must be built into the app, because native code cannot be downloaded. Other '
           'pure-Dart packages work when your own code and theirs pass the downloaded-code '
           'checks, and the ones below are built in because they do not.', '',
           'Use the version listed. A project that asks for another version of one of these '
           'packages is told which one to use.', '',
           '## Packages with native code', '',
           '| Package | Version | Use |', '| --- | --- | --- |']
    out += [f"| `{e['name']}` | {version_of(versions, e['name'])} | {PURPOSE[e['name']]} |" for e in native]
    out += ['', '## Pure-Dart packages built in', '',
            f'{REASON}.', '',
            '| Package | Version | Use |', '| --- | --- | --- |']
    out += [f"| `{e['name']}` | {version_of(versions, e['name'])} | {PURPOSE[e['name']]} |" for e in dart]
    out += ['', '## Permissions', '',
            'The runner asks iOS for these. A project that uses one shows the system prompt '
            'with the text below. `permission_handler` only includes the ones turned on in '
            'the runner, so a permission that is not listed cannot be requested.', '',
            '| Permission | Text shown |', '| --- | --- |']
    shown = set()
    for macro in enabled:
        keys = USAGE_KEYS[macro]
        if not keys:
            out.append(f"| {macro.removeprefix('PERMISSION_').replace('_', ' ').title()} "
                       "| Asked with the system's own prompt |")
        for key in keys:
            if key not in shown:
                shown.add(key)
                out.append(f'| `{key}` | {info[key]} |')
    for key in sorted(k for k in info if k.startswith('NS') and k.endswith('UsageDescription')):
        if key not in shown:
            shown.add(key)
            out.append(f'| `{key}` | {info[key]} |')
    out += ['', '## Keys and secrets', '',
            'Projects bring their own keys. The runner has none of its own and stores none.', '',
            '- **Where keys live.** Put them in a file that is not committed and start with '
            '`--dart-define-from-file keys.json` (or `--dart-define NAME=value`). Read them in '
            'the project with `String.fromEnvironment`. They are compiled into the project that '
            'goes to the paired phone over the pinned TLS connection, held in memory there, and '
            'never put on a command line or in the terminal. The server warns when the file is '
            'inside a git project that would commit it.',
            '- **Server keys are refused.** Before a project is sent, its code, its assets, a '
            '`.env` file and its defines are searched for keys that belong on a server: Stripe '
            'secret and restricted keys, AWS access keys, private keys, service accounts, '
            'Supabase `service_role` keys and similar. The project is not compiled and the '
            'report names the place and the kind, never the key. `--allow-secrets` overrides '
            'this.',
            '- **Keys meant for apps are fine,** such as a Stripe publishable key, a Sentry DSN, '
            'a Firebase API key and a Google Maps key. Restrict them in their consoles to the '
            'runner\'s bundle ID, `dev.zapbird.runner`.',
            '- **Google Maps** reads its key natively. The project sends it at start with '
            '`const MethodChannel(\'dev.zapbird/keys\').invokeMethod(\'googleMaps\', key)`, '
            'before the first map. The runner checks its shape and keeps it only in the SDK.',
            '- **Firebase** starts from options in Dart, so no `GoogleService-Info.plist` is '
            'needed. Add the runner\'s bundle ID as an iOS app in the Firebase project. Use the real '
            'API key from the console: iOS closes the whole app on one that is not 39 characters '
            'starting with "A", so the server refuses to send a project with such a key written '
            'in its `FirebaseOptions`.',
            '- **AdMob** uses Google\'s public test application ID, so only test ads are '
            'supported.',
            '- **Push, NFC and Sign in with Apple** need entitlements, which only a paid account '
            'can add. They are off by default. See below.',
            '- **Links.** The runner opens for `zapbird://` links, and `app_links` delivers them '
            'to the project. Treat them as untrusted input. Any app or web page can open one.', '',
            '## Signing in', '',
            '**Sign in with Apple** (`sign_in_with_apple`), push messages (`firebase_messaging`, '
            '`onesignal_flutter`) and NFC (`nfc_manager`) need capabilities that only a paid '
            'Apple developer account can add. They are off by default so the runner installs '
            'with a free account. With a paid account, add '
            '`ZAPBIRD_ENTITLEMENTS = Runner/RunnerPaid.entitlements` to '
            '`apps/runner/ios/Flutter/LocalSigning.xcconfig`. Push also needs your Apple push '
            'key uploaded to Firebase or OneSignal for the runner\'s bundle ID. The Apple '
            'identity token is issued for the runner\'s bundle ID, '
            '`dev.zapbird.runner`, so a backend must accept that ID as an audience.', '',
            '**Google** cannot use `google_sign_in`, which needs the app\'s own client ID and '
            'URL scheme written into `Info.plist`. Use `flutter_appauth` with your own Google '
            '**iOS** OAuth client and the redirect '
            '`com.googleusercontent.apps.<client number>:/oauth2redirect`. The system browser '
            'sheet returns to the app without the scheme being registered. Pass the ID token '
            'to Firebase with `GoogleAuthProvider.credential` or to Supabase with '
            '`signInWithIdToken`.', '',
            '**Other providers** work through `flutter_appauth` (OpenID Connect) or '
            '`flutter_web_auth_2` (any page that ends on a custom address). Flows that need '
            'the runner to register a URL scheme, such as `signInWithOAuth` in Supabase or '
            '`signInWithProvider` in Firebase, do not work, because the scheme cannot be '
            'added after the app is built.', '',
            'These sign-in routes compile and the runner builds with them; they have not been '
            'checked on a device.', '',
            '## Not included', '',
            'Anything with native code that is not listed above, for example '
            'calendars, maps SDKs with API keys, push notifications, in-app '
            'purchases, `google_sign_in`, ads and background tasks. Using one gives a '
            'clear error when the project starts, naming the package. A custom runner '
            'containing them is future work.', '',
            'Plain network access to local addresses (`http://192.168...`) is allowed. Other '
            'plain `http://` addresses are blocked by iOS, as in any app.', '']
    return '\n'.join(out)


def main():
    found = problems()
    document = render()
    if '--check' in sys.argv:
        if DOCUMENT.exists() and DOCUMENT.read_text() != document:
            found.append('docs/compatibility/runner-packages.md is out of date. '
                         'Run tooling/generate_runner_packages.py.')
        if found:
            print('\n'.join(found), file=sys.stderr)
            return 1
        print('Runner packages, permissions and any existing document are consistent.')
        return 0
    if found:
        print('\n'.join(found), file=sys.stderr)
        return 1
    DOCUMENT.parent.mkdir(parents=True, exist_ok=True)
    DOCUMENT.write_text(document)
    print(f'Wrote {DOCUMENT.relative_to(ROOT)}')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
