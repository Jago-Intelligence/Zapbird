#!/bin/sh
set -eu
artifacts="$PROJECT_DIR/../artifacts"
frameworks="$TARGET_BUILD_DIR/$FRAMEWORKS_FOLDER_PATH"
mkdir -p "$frameworks"
embed() {
  /usr/bin/ditto "$1" "$frameworks/$(basename "$1")"
  if [ "${CODE_SIGNING_ALLOWED:-NO}" = YES ] && [ -n "${EXPANDED_CODE_SIGN_IDENTITY:-}" ]; then
    /usr/bin/codesign --force --sign "$EXPANDED_CODE_SIGN_IDENTITY" "$frameworks/$(basename "$1")"
  fi
}
for name in Flutter App; do
  embed "$artifacts/$name.framework"
done
# Frameworks for packages with native build hooks, such as objective_c.
if [ -d "$artifacts/NativeAssets" ]; then
  for framework in "$artifacts"/NativeAssets/*.framework; do
    [ -d "$framework" ] && embed "$framework"
  done
fi
