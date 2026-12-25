abstract final class ProjectLimits {
  static const files = 64;
  static const fileBytes = 65536;
  static const sourceBytes = 524288;
  static const assets = 32;
  static const assetBytes = 131072;
  static const totalAssetBytes = 393216;
  static const assetPixels = 8388608;
}

bool safeProjectPath(String value) =>
    value.length <= 240 &&
    !value.contains('\\') &&
    value
        .split('/')
        .every(
          (part) =>
              part != '.' &&
              part != '..' &&
              RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$').hasMatch(part),
        );
