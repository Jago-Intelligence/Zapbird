import json
from pathlib import Path
import re
from urllib.parse import unquote, urlparse

ROOT = Path(__file__).resolve().parents[1]
ALLOWED = {
    'zapbird_workspace': set(),
    'dart_eval': {'args', 'analyzer', 'collection', 'directed_graph', 'glob', 'json_annotation', 'pubspec_parse', 'path', 'pub_semver', 'package_config', 'dart_style', 'change_case', 'yaml'},
    'flutter_eval': {'flutter', 'dart_eval', 'http', 'path_provider'},
    'zapbird_flutter_adapter': {'flutter', 'flutter_eval', 'dart_eval', 'zapbird_protocol', 'zapbird_runtime'},
    'zapbird_bundled': {'flutter', 'animations', 'app_links', 'audioplayers', 'auto_size_text', 'battery_plus', 'bloc', 'cached_network_image', 'camera', 'carousel_slider', 'chewie', 'cloud_firestore', 'cloud_functions', 'confetti', 'connectivity_plus', 'crypto', 'csv', 'cupertino_icons', 'dartz', 'device_info_plus', 'dio', 'drift', 'drift_flutter', 'easy_refresh', 'encrypt', 'equatable', 'file_picker', 'firebase_analytics', 'firebase_auth', 'firebase_core', 'firebase_crashlytics', 'firebase_database', 'firebase_messaging', 'firebase_remote_config', 'firebase_storage', 'fl_chart', 'flutter_animate', 'flutter_appauth', 'flutter_bloc', 'flutter_blue_plus', 'flutter_contacts', 'flutter_dotenv', 'flutter_hooks', 'flutter_image_compress', 'flutter_local_notifications', 'flutter_map', 'flutter_markdown_plus', 'flutter_mobx', 'flutter_rating_bar', 'flutter_riverpod', 'flutter_screenutil', 'flutter_secure_storage', 'flutter_slidable', 'flutter_spinkit', 'flutter_staggered_grid_view', 'flutter_stripe', 'flutter_svg', 'flutter_tts', 'flutter_web_auth_2', 'flutter_widget_from_html_core', 'font_awesome_flutter', 'fpdart', 'freezed_annotation', 'gal', 'geocoding', 'geolocator', 'get', 'get_it', 'get_storage', 'go_router', 'google_fonts', 'google_maps_flutter', 'google_mobile_ads', 'hive', 'hive_flutter', 'hooks_riverpod', 'http', 'image', 'image_cropper', 'image_picker', 'in_app_review', 'infinite_scroll_pagination', 'intl', 'json_annotation', 'just_audio', 'jwt_decoder', 'latlong2', 'local_auth', 'location', 'logger', 'lottie', 'mobile_scanner', 'mobx', 'network_info_plus', 'nfc_manager', 'onesignal_flutter', 'open_filex', 'package_info_plus', 'path_provider', 'pdf', 'pdfx', 'percent_indicator', 'permission_handler', 'photo_manager', 'photo_view', 'pinput', 'printing', 'provider', 'qr_flutter', 'razorpay_flutter', 'record', 'rxdart', 'screen_brightness', 'sensors_plus', 'sentry_flutter', 'share_plus', 'shared_preferences', 'shimmer', 'sign_in_with_apple', 'smooth_page_indicator', 'socket_io_client', 'speech_to_text', 'sqflite', 'supabase_flutter', 'timeago', 'url_launcher', 'uuid', 'vibration', 'video_player', 'video_thumbnail', 'wakelock_plus', 'web_socket_channel', 'webview_flutter', 'xml', 'youtube_player_iframe'},
    'zapbird_cli': {'zapbird_server', 'yaml', 'yaml_edit'},
    'zapbird_protocol': set(),
    'zapbird_runtime': {'crypto', 'dart_eval', 'zapbird_protocol'},
    'zapbird_transport': {'zapbird_protocol'},
    'zapbird_server': {'analyzer', 'yaml', 'crypto', 'qr', 'zapbird_protocol', 'zapbird_runtime', 'zapbird_transport'},
    'zapbird_runner': {'app_links', 'app_settings', 'flutter_inappwebview', 'flutter_keyboard_visibility', 'flutter_timezone', 'quick_actions', 'audioplayers', 'battery_plus', 'cached_network_image', 'camera', 'cloud_firestore', 'cloud_functions', 'connectivity_plus', 'device_info_plus', 'dio', 'drift', 'drift_flutter', 'easy_refresh', 'file_picker', 'firebase_analytics', 'firebase_auth', 'firebase_core', 'firebase_crashlytics', 'firebase_database', 'firebase_messaging', 'firebase_remote_config', 'firebase_storage', 'fl_chart', 'flutter', 'flutter_animate', 'flutter_appauth', 'flutter_blue_plus', 'flutter_contacts', 'zapbird_flutter_adapter', 'zapbird_protocol', 'zapbird_runtime', 'zapbird_transport', 'flutter_hooks', 'flutter_image_compress', 'flutter_local_notifications', 'flutter_localizations', 'flutter_map', 'flutter_mobx', 'flutter_secure_storage', 'flutter_slidable', 'flutter_staggered_grid_view', 'flutter_stripe', 'flutter_svg', 'flutter_tts', 'flutter_web_auth_2', 'flutter_widget_from_html_core', 'gal', 'geocoding', 'geolocator', 'get_storage', 'google_fonts', 'google_maps_flutter', 'google_mobile_ads', 'hooks_riverpod', 'image_cropper', 'image_picker', 'in_app_review', 'intl', 'just_audio', 'jwt_decoder', 'latlong2', 'local_auth', 'location', 'logger', 'lottie', 'mobile_scanner', 'mobx', 'network_info_plus', 'nfc_manager', 'onesignal_flutter', 'open_filex', 'package_info_plus', 'path_provider', 'pdfx', 'permission_handler', 'photo_manager', 'photo_view', 'printing', 'razorpay_flutter', 'record', 'screen_brightness', 'sensors_plus', 'sentry_flutter', 'share_plus', 'shared_preferences', 'shimmer', 'sign_in_with_apple', 'smooth_page_indicator', 'socket_io_client', 'speech_to_text', 'sqflite', 'supabase_flutter', 'url_launcher', 'vibration', 'video_player', 'video_thumbnail', 'wakelock_plus', 'webview_flutter'},
}

config_path = ROOT / '.dart_tool/package_config.json'
config = json.loads(config_path.read_text())
for package in config['packages']:
    uri = urlparse(package['rootUri'])
    directory = Path(unquote(uri.path))
    if not uri.scheme:
        directory = config_path.parent / directory
    if package['name'] in {'flutter_eval', 'dart_eval'} and directory.resolve() != (ROOT / 'third_party' / package['name']).resolve():
        raise SystemExit(f"{package['name']} must resolve to the reviewed vendored source")
    if directory.resolve().is_relative_to(ROOT / 'experiments'):
        raise SystemExit('Core resolution must not include local experiments')
graph = json.loads((ROOT / '.dart_tool/package_graph.json').read_text())
if set(graph['roots']) != set(ALLOWED):
    raise SystemExit('Workspace membership requires an explicit boundary review')
for package in graph['packages']:
    name = package['name']
    if name not in ALLOWED:
        continue
    if set(package['dependencies']) - ALLOWED[name]:
        raise SystemExit(f'Unreviewed dependencies in {name}')
    allowed_dev = {'analyzer'} if name == 'zapbird_workspace' else {'flutter_test', 'crypto', 'zapbird_server', 'zapbird_transport'} if name == 'zapbird_flutter_adapter' else {'test'} if name in {'zapbird_cli', 'zapbird_protocol', 'zapbird_runtime', 'zapbird_transport', 'zapbird_server'} else ({'flutter_test'} if name in {'zapbird_runner', 'zapbird_flutter_adapter', 'native_preview', 'zapbird_bundled'} else set())
    if name == 'zapbird_cli':
        allowed_dev = allowed_dev | {'crypto'}
    if set(package['devDependencies']) - allowed_dev:
        raise SystemExit(f'Unreviewed development dependencies in {name}')
for name in ('zapbird_protocol', 'zapbird_runtime'):
    for path in (ROOT / 'packages' / name / 'lib').rglob('*.dart'):
        imports = re.findall(r'''(?:import|export)\s+['"]([^'"]+)['"]''', path.read_text())
        if any(value in {'dart:io', 'dart:ffi', 'dart:ui'} for value in imports):
            raise SystemExit(f'Platform dependency in pure-Dart core: {path.name}')
print('Workspace dependencies and pure-Dart boundaries verified.')
