import 'dart:convert';
import 'dart:typed_data';
import 'contract_exception.dart';
import 'json_fields.dart';

/// What the project being previewed calls itself: the name under its icon, its
/// bundle identifiers and the icon, so the runner can show the project as the
/// app it will be and not as a folder name.
final class AppInfo {
  const AppInfo({required this.name, this.bundleId, this.androidId, this.icon});

  static const maxName = 80;
  static const maxId = 160;
  static const maxIconBytes = 96 * 1024;

  /// A large enough limit for the message: the icon is sent as base64.
  static const maxMessageBytes = 160 * 1024;

  final String name;

  /// The iOS bundle identifier, such as `com.example.myapp`.
  final String? bundleId;

  /// The Android application id.
  final String? androidId;

  /// The icon as a PNG, small enough to send in the message.
  final Uint8List? icon;

  static final _id = RegExp(r'^[A-Za-z0-9._-]{1,160}$');

  factory AppInfo.fromJson(Object? value) {
    if (value is! Map<String, Object?>) {
      throw const ContractException(ContractError.invalidShape);
    }
    schemaVersion(value['schemaVersion']);
    const allowed = {'schemaVersion', 'name', 'bundleId', 'androidId', 'icon'};
    if (!value.keys.every(allowed.contains)) {
      throw const ContractException(ContractError.invalidShape);
    }
    final name = value['name'];
    if (name is! String || name.isEmpty || name.length > maxName) {
      throw const ContractException(ContractError.invalidValue);
    }
    String? id(Object? raw) => raw == null ? null : stringField(raw, _id);
    Uint8List? icon;
    final raw = value['icon'];
    if (raw != null) {
      if (raw is! String || raw.length > maxIconBytes * 2) {
        throw const ContractException(ContractError.limitExceeded);
      }
      try {
        icon = base64Decode(raw);
      } on FormatException {
        throw const ContractException(ContractError.invalidValue);
      }
      // A PNG starts with its signature; anything else is not an icon.
      if (icon.length > maxIconBytes ||
          icon.length < 8 ||
          icon[0] != 0x89 ||
          icon[1] != 0x50 ||
          icon[2] != 0x4E ||
          icon[3] != 0x47) {
        throw const ContractException(ContractError.invalidValue);
      }
    }
    return AppInfo(
      name: name,
      bundleId: id(value['bundleId']),
      androidId: id(value['androidId']),
      icon: icon,
    );
  }

  factory AppInfo.decode(List<int> bytes) {
    if (bytes.isEmpty || bytes.length > maxMessageBytes) {
      throw const ContractException(ContractError.limitExceeded);
    }
    try {
      return AppInfo.fromJson(jsonDecode(utf8.decode(bytes)));
    } on FormatException {
      throw const ContractException(ContractError.invalidJson);
    }
  }

  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'name': name,
    if (bundleId != null) 'bundleId': bundleId,
    if (androidId != null) 'androidId': androidId,
    if (icon != null) 'icon': base64Encode(icon!),
  };
}
