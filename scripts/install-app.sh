#!/usr/bin/env bash
set -euo pipefail
# Install the Mac fork beside upstream. Keep the user's scrawl CLI and updater intact.
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_DIR="${SCRAWL_APP_DIR:-${HOME}/Applications/Scrawl Parakeet.app}"
CONTENTS_DIR="${APP_DIR}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"
BUNDLE_ID="com.github.chountalas.scrawl"
IDENTITY="${SCRAWL_SIGN_ID:--}"

cd "${REPO_DIR}"
if [[ -e "${APP_DIR}" || -L "${APP_DIR}" ]]; then
  installed="$(plutil -extract CFBundleIdentifier raw "${CONTENTS_DIR}/Info.plist" 2>/dev/null || true)"
  if [[ -L "${APP_DIR}" || "${installed}" != "${BUNDLE_ID}" ]]; then
    echo "Refusing to replace a different app at ${APP_DIR}" >&2
    exit 1
  fi
  if /usr/sbin/lsof -t "${MACOS_DIR}/scrawl" >/dev/null 2>&1; then
    echo "Quit Scrawl Parakeet and run this again." >&2
    exit 1
  fi
fi
taskpolicy -c utility cargo build -j 3 --offline --locked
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
codesign --force --timestamp=none --sign "${IDENTITY}" "${APP_DIR}"
codesign --verify --deep --strict "${APP_DIR}"

if [[ "${SCRAWL_NO_LAUNCH:-0}" != "1" ]]; then
  open "${APP_DIR}"
fi
