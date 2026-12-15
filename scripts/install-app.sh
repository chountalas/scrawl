#!/usr/bin/env bash
set -euo pipefail
# Install the Mac fork beside upstream. Keep the user's scrawl CLI and updater intact.
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_DIR="${SCRAWL_APP_DIR:-${HOME}/Applications/Scrawl Parakeet.app}"
BUNDLE_ID="com.github.chountalas.scrawl"

cd "${REPO_DIR}"
source scripts/install-mac-bundle.sh
scrawl_check_destination "$APP_DIR"

IDENTITY="${SCRAWL_SIGN_ID:-}"
if [[ -z "$IDENTITY" ]]; then
  signer=""
  if [[ -d "$APP_DIR" ]]; then
    signer="$(codesign -dvvv "$APP_DIR" 2>&1 | sed -n 's/^Authority=//p' | sed -n '1p')"
  fi
  # A team can hold several identities. Match the installed signer, then use its fingerprint.
  IDENTITY="$(security find-identity -v -p codesigning | awk -F'"' -v signer="$signer" '
    $2 ~ /^Developer ID Application: / && (signer == "" || $2 == signer) {
      split($1, fields, " ")
      print fields[2]
    }' | sort -u)"
  if [[ -z "$IDENTITY" && -z "$signer" ]]; then
    echo "No Developer ID Application available. Ad hoc builds may need permissions again." >&2
    IDENTITY="-"
  elif [[ ! "$IDENTITY" =~ ^[[:xdigit:]]{40}$ ]]; then
    echo "Cannot choose one Developer ID Application. Set SCRAWL_SIGN_ID to its certificate fingerprint." >&2
    exit 1
  fi
fi

taskpolicy -c utility cargo build -j 3 --offline --locked
# Stage beside the destination so macOS can exchange the two bundles in one rename.
APP_PARENT="$(dirname "$APP_DIR")"
mkdir -p "$APP_PARENT"
STAGE="$(mktemp -d "$APP_PARENT/.scrawl-install.XXXXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
BUNDLE="$STAGE/Scrawl Parakeet.app"
CONTENTS_DIR="$BUNDLE/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"
VERSION="$(sed -n 's/^version = "\(.*\)"/\1/p' Cargo.toml | head -1)"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"
for binary in scrawl scrawl-helper scrawl-parakeet; do
  install -m 755 "target/debug/${binary}" "${MACOS_DIR}/${binary}"
done

if [[ -f "${REPO_DIR}/assets/Scrawl.icns" ]]; then
  cp -f "${REPO_DIR}/assets/Scrawl.icns" "${RESOURCES_DIR}/Scrawl.icns"
fi

cat > "${CONTENTS_DIR}/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>scrawl</string>
  <key>CFBundleIconFile</key>
  <string>Scrawl</string>
  <key>CFBundleIdentifier</key>
  <string>${BUNDLE_ID}</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>Scrawl Parakeet</string>
  <key>CFBundleDisplayName</key>
  <string>Scrawl Parakeet</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${VERSION}</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>15.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSScreenCaptureUsageDescription</key>
  <string>Scrawl captures your screen to build annotated agent bundles.</string>
  <key>NSMicrophoneUsageDescription</key>
  <string>Scrawl records your voice to align transcripts with keyframes.</string>
  <key>NSCameraUsageDescription</key>
  <string>Scrawl mirrors and records a cabled iPhone's screen.</string>
  <key>NSSpeechRecognitionUsageDescription</key>
  <string>Scrawl transcribes your narration on this Mac.</string>
  <key>NSAppleEventsUsageDescription</key>
  <string>Scrawl reads the address of the browser tab you captured, to send a capture of a dev site to its project's session.</string>
  <key>CFBundleURLTypes</key>
  <array>
    <dict>
      <key>CFBundleURLName</key>
      <string>${BUNDLE_ID}</string>
      <key>CFBundleURLSchemes</key>
      <array>
        <string>scrawl</string>
      </array>
    </dict>
  </array>
</dict>
</plist>
PLIST

# No upstream Sparkle feed. An upstream update would remove the bundled engine.
for helper in helper parakeet; do
  codesign --force --timestamp=none --sign "${IDENTITY}" --identifier "${BUNDLE_ID}.${helper}" "${MACOS_DIR}/scrawl-${helper}"
done
codesign --force --timestamp=none --sign "${IDENTITY}" "${BUNDLE}"
scrawl_install_bundle "$BUNDLE" "$APP_DIR"

if [[ "${SCRAWL_NO_LAUNCH:-0}" != "1" ]]; then
  open "${APP_DIR}"
fi
