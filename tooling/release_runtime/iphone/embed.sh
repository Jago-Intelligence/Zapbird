#!/bin/sh
set -eu
artifacts="$PROJECT_DIR/../artifacts"
frameworks="$TARGET_BUILD_DIR/$FRAMEWORKS_FOLDER_PATH"
mkdir -p "$frameworks"
for name in Flutter App; do
  /usr/bin/ditto "$artifacts/$name.framework" "$frameworks/$name.framework"
  if [ "${CODE_SIGNING_ALLOWED:-NO}" = YES ] && [ -n "${EXPANDED_CODE_SIGN_IDENTITY:-}" ]; then
    /usr/bin/codesign --force --sign "$EXPANDED_CODE_SIGN_IDENTITY" "$frameworks/$name.framework"
  fi
done
