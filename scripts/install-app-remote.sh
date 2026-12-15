#!/usr/bin/env bash
# Copy this Mac's signed fork to a named Mac. No checkout, signing identity or CLI changes there.
set -euo pipefail

HOST="${1:?Usage: install-app-remote.sh HOST}"
APP="Scrawl Parakeet.app"
LOCAL="${HOME}/Applications/${APP}"
test "$(plutil -extract CFBundleIdentifier raw "${LOCAL}/Contents/Info.plist")" = com.github.chountalas.scrawl
codesign --verify --deep --strict "${LOCAL}"

REMOTE_INSTALL="$(cat <<'REMOTE'
set -eu
app="$HOME/Applications/Scrawl Parakeet.app"
mkdir -p "$HOME/Applications"
stage="$(mktemp -d "$HOME/Applications/.scrawl-install.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
/usr/bin/tar -xf - -C "$stage"
bundle="$stage/Scrawl Parakeet.app"
codesign --verify --deep --strict "$bundle"
test "$(plutil -extract CFBundleIdentifier raw "$bundle/Contents/Info.plist")" = com.github.chountalas.scrawl
if [ -e "$app" ] || [ -L "$app" ]; then
  installed="$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist" 2>/dev/null || true)"
  if [ -L "$app" ] || [ "$installed" != com.github.chountalas.scrawl ]; then
    echo "Refusing to replace a different app at $app" >&2
    exit 1
  fi
  if /usr/sbin/lsof -t "$app/Contents/MacOS/scrawl" >/dev/null 2>&1; then
    echo "Quit Scrawl Parakeet on this Mac and run this again." >&2
    exit 1
  fi
fi
/usr/bin/ditto "$bundle" "$app"
codesign --verify --deep --strict "$app"
open "$app"
REMOTE
)"
/usr/bin/tar -cf - -C "${HOME}/Applications" "${APP}" | ssh -- "${HOST}" "${REMOTE_INSTALL}"
