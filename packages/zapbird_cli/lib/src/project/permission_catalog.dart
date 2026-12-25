/// What a store build needs for one capability: the keys iOS reads from
/// `Info.plist` and the permissions Android reads from `AndroidManifest.xml`.
///
/// In Zapbird the runner already declares all of these, so a project works on
/// the phone without them. The developer's own app does not, which is what
/// `zapbird.yaml` and `zapbird config apply` are for.
final class PermissionSpec {
  const PermissionSpec(
    this.id, {
    required this.title,
    this.iosUsageKeys = const [],
    this.iosBackgroundModes = const [],
    this.android = const [],
    this.manual = const [],
    this.example,
  });

  /// The name used in `zapbird.yaml`, such as `camera`.
  final String id;

  /// Short words for a person, such as "the camera".
  final String title;

  /// Info.plist keys whose text iOS shows when it asks the user. They all get
  /// the permission's `reason`.
  final List<String> iosUsageKeys;

  /// Values added to `UIBackgroundModes`.
  final List<String> iosBackgroundModes;

  /// `android.permission.*` names.
  final List<String> android;

  /// Steps no file edit can do, such as turning on a capability in Xcode.
  final List<String> manual;

  /// A reason to start from, shown in the placeholder.
  final String? example;

  /// iOS shows a reason for this permission, so the developer must write one.
  bool get needsReason => iosUsageKeys.isNotEmpty;
}

/// Setup a package needs that is not a permission: a key or a config file the
/// developer supplies.
final class PackageSetup {
  const PackageSetup(this.package, this.steps, {this.files = const []});
  final String package;
  final List<String> steps;

  /// Files that must exist in the project, relative to its root. Each one that
  /// is missing is reported.
  final List<String> files;
}

abstract final class PermissionCatalog {
  static const _internet = PermissionSpec(
    'internet',
    title: 'the internet',
    android: ['android.permission.INTERNET'],
  );

  static const all = <PermissionSpec>[
    _internet,
    PermissionSpec(
      'notifications',
      title: 'notifications',
      android: ['android.permission.POST_NOTIFICATIONS'],
    ),
    PermissionSpec(
      'push',
      title: 'push notifications',
      iosBackgroundModes: ['remote-notification'],
      android: ['android.permission.POST_NOTIFICATIONS'],
      manual: [
        'iOS: in Xcode, Runner target → Signing & Capabilities → add "Push Notifications".',
        'iOS: upload an APNs key for your app id to your push provider.',
      ],
    ),
    PermissionSpec(
      'camera',
      title: 'the camera',
      iosUsageKeys: ['NSCameraUsageDescription'],
      android: ['android.permission.CAMERA'],
      example: 'Take a photo for your profile picture.',
    ),
    PermissionSpec(
      'microphone',
      title: 'the microphone',
      iosUsageKeys: ['NSMicrophoneUsageDescription'],
      android: ['android.permission.RECORD_AUDIO'],
      example: 'Record sound for your videos.',
    ),
    PermissionSpec(
      'photos',
      title: 'the photo library',
      iosUsageKeys: [
        'NSPhotoLibraryUsageDescription',
        'NSPhotoLibraryAddUsageDescription',
      ],
      example: 'Choose a picture from your library and save edited ones.',
    ),
    PermissionSpec(
      'location',
      title: 'location while the app is open',
      iosUsageKeys: ['NSLocationWhenInUseUsageDescription'],
      android: [
        'android.permission.ACCESS_FINE_LOCATION',
        'android.permission.ACCESS_COARSE_LOCATION',
      ],
      example: 'Show places near you.',
    ),
    PermissionSpec(
      'bluetooth',
      title: 'Bluetooth',
      iosUsageKeys: ['NSBluetoothAlwaysUsageDescription'],
      android: [
        'android.permission.BLUETOOTH_SCAN',
        'android.permission.BLUETOOTH_CONNECT',
      ],
      example: 'Connect to your fitness tracker.',
    ),
    PermissionSpec(
      'contacts',
      title: 'contacts',
      iosUsageKeys: ['NSContactsUsageDescription'],
      android: [
        'android.permission.READ_CONTACTS',
        'android.permission.WRITE_CONTACTS',
      ],
      example: 'Find friends who already use the app.',
    ),
    PermissionSpec(
      'biometrics',
      title: 'Face ID and fingerprint',
      iosUsageKeys: ['NSFaceIDUsageDescription'],
      android: ['android.permission.USE_BIOMETRIC'],
      example: 'Unlock the app with Face ID.',
    ),
    PermissionSpec(
      'speech',
      title: 'speech recognition',
      iosUsageKeys: ['NSSpeechRecognitionUsageDescription'],
      example: 'Turn what you say into text.',
    ),
    PermissionSpec(
      'nfc',
      title: 'NFC',
      iosUsageKeys: ['NFCReaderUsageDescription'],
      android: ['android.permission.NFC'],
      manual: [
        'iOS: in Xcode, Runner target → Signing & Capabilities → add "Near Field Communication Tag Reading".',
      ],
      example: 'Read your membership card.',
    ),
    PermissionSpec(
      'vibration',
      title: 'vibration',
      android: ['android.permission.VIBRATE'],
    ),
    PermissionSpec(
      'sign_in_with_apple',
      title: 'Sign in with Apple',
      manual: [
        'iOS: in Xcode, Runner target → Signing & Capabilities → add "Sign in with Apple".',
      ],
    ),
  ];

  static PermissionSpec? byId(String id) {
    for (final spec in all) {
      if (spec.id == id) return spec;
    }
    return null;
  }

  /// What each package needs once a project imports it. Only the packages the
  /// runner bundles are listed, since those are the ones a Zapbird project can
  /// use.
  static const packages = <String, List<String>>{
    'http': ['internet'],
    'dio': ['internet'],
    'cached_network_image': ['internet'],
    'google_fonts': ['internet'],
    'video_player': ['internet'],
    'webview_flutter': ['internet'],
    'flutter_inappwebview': ['internet'],
    'supabase': ['internet'],
    'supabase_flutter': ['internet'],
    'firebase_core': ['internet'],
    'firebase_auth': ['internet'],
    'cloud_firestore': ['internet'],
    'firebase_storage': ['internet'],
    'firebase_database': ['internet'],
    'firebase_messaging': ['internet', 'push'],
    'onesignal_flutter': ['internet', 'push'],
    'google_maps_flutter': ['internet'],
    'flutter_local_notifications': ['notifications'],
    'camera': ['camera', 'microphone'],
    'image_picker': ['camera', 'photos'],
    'mobile_scanner': ['camera'],
    'photo_manager': ['photos'],
    'gal': ['photos'],
    'geolocator': ['location'],
    'location': ['location'],
    'geocoding': ['internet'],
    'flutter_blue_plus': ['bluetooth'],
    'flutter_contacts': ['contacts'],
    'local_auth': ['biometrics'],
    'record': ['microphone'],
    'speech_to_text': ['microphone', 'speech'],
    'nfc_manager': ['nfc'],
    'vibration': ['vibration'],
    'sign_in_with_apple': ['sign_in_with_apple'],
  };

  /// Keys and files that only the developer has.
  static const setup = <PackageSetup>[
    PackageSetup(
      'firebase_core',
      [
        'Add your Firebase config files (run flutterfire configure in the project).',
      ],
      files: [
        'ios/Runner/GoogleService-Info.plist',
        'android/app/google-services.json',
      ],
    ),
    PackageSetup('google_maps_flutter', [
      'Add your own Google Maps API key: in AndroidManifest.xml as com.google.android.geo.API_KEY, and on iOS with GMSServices.provideAPIKey in AppDelegate.',
    ]),
    PackageSetup('onesignal_flutter', [
      'Set your OneSignal app id in code and upload your APNs key to OneSignal.',
    ]),
    PackageSetup('firebase_messaging', [
      'Upload your APNs key in the Firebase console (Project settings → Cloud Messaging).',
    ]),
  ];
}
