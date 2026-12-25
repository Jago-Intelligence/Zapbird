#!/bin/sh
# Installs zapbird, then the runner SDK for this computer:
#   curl -fsSL https://get.zapbird.dev/cli/install.sh | sh
set -eu

base=${ZAPBIRD_DOWNLOAD_URL:-https://get.zapbird.dev/cli}
target=${ZAPBIRD_BIN:-$HOME/.zapbird/bin}

case "$(uname -s)" in
  Darwin) os=macos ;;
  Linux) os=linux ;;
  *) echo "zapbird does not support $(uname -s) with this installer. On Windows use install.ps1." >&2; exit 1 ;;
esac
case "$(uname -m)" in
  arm64 | aarch64) arch=arm64 ;;
  x86_64 | amd64) arch=x64 ;;
  *) echo "zapbird does not support the $(uname -m) processor." >&2; exit 1 ;;
esac
name=zapbird-$os-$arch

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

echo "Downloading zapbird for $os-$arch..."
curl -fsSL "$base/$name" -o "$work/$name" || { echo "Could not download $base/$name" >&2; exit 1; }
curl -fsSL "$base/$name.sha256" -o "$work/sum" || { echo "Could not download the checksum." >&2; exit 1; }
curl -fsSL "$base/$name.sig" -o "$work/sig" || { echo "Could not download the signature." >&2; exit 1; }
expected=$(cut -d ' ' -f1 "$work/sum")
if command -v shasum >/dev/null 2>&1; then
  actual=$(shasum -a 256 "$work/$name" | cut -d ' ' -f1)
else
  actual=$(sha256sum "$work/$name" | cut -d ' ' -f1)
fi
if [ "$expected" != "$actual" ]; then
  echo "The download does not match its checksum. Nothing was installed." >&2
  exit 1
fi

# The program is signed with the publisher's key, so a changed file on the server is caught.
cat > "$work/key.pem" <<'KEY'
-----BEGIN PUBLIC KEY-----
MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEmH+4VivN9DKmXV4oFvDDZpxDDcPx
gIzy7k+0gH8ALu/qPGUWQ0IpIQ/atkSXGZTDc3oCWfs9SQkjjFLPrWRqgQ==
-----END PUBLIC KEY-----
KEY
if ! command -v openssl >/dev/null 2>&1; then
  echo "OpenSSL is needed to check that the download is signed by the publisher, and was not found." >&2
  exit 1
fi
openssl base64 -d -A -in "$work/sig" -out "$work/sig.bin" 2>/dev/null || { echo "The signature is not readable. Nothing was installed." >&2; exit 1; }
if ! openssl dgst -sha256 -verify "$work/key.pem" -signature "$work/sig.bin" "$work/$name" >/dev/null 2>&1; then
  echo "The download is not signed by the publisher. Nothing was installed." >&2
  exit 1
fi

mkdir -p "$target"
install -m 755 "$work/$name" "$target/zapbird"
echo "Installed $target/zapbird"

case ":$PATH:" in
  *":$target:"*) ;;
  *)
    line="export PATH=\"$target:\$PATH\""
    added=no
    for profile in "$HOME/.zshrc" "$HOME/.bashrc"; do
      if [ -f "$profile" ] && ! grep -qF "$target" "$profile"; then
        printf '\n# zapbird\n%s\n' "$line" >> "$profile"
        added=yes
      fi
    done
    if [ "$added" = yes ]; then
      echo "Added zapbird to your PATH. Open a new terminal to use it."
    else
      echo "Add zapbird to your PATH: $line"
    fi
    ;;
esac

echo
echo "Installing the runner SDK for this computer..."
if "$target/zapbird" sdk install; then
  echo
  echo "Done. Check everything with: zapbird doctor"
else
  echo
  echo "zapbird is installed, but the SDK was not. Try again later with: zapbird sdk install" >&2
fi
