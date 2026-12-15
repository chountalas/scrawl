#!/usr/bin/env bash
# Copy this Mac's signed fork to a named Mac. No checkout, signing identity or CLI changes there.
set -euo pipefail

HOST="${1:?Usage: install-app-remote.sh HOST}"
APP="Scrawl Parakeet.app"
LOCAL="${HOME}/Applications/${APP}"
test "$(plutil -extract CFBundleIdentifier raw "${LOCAL}/Contents/Info.plist")" = com.github.chountalas.scrawl
codesign --verify --deep --strict "${LOCAL}"

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REMOTE_INSTALL="$(cat "$REPO_DIR/scripts/install-mac-bundle.sh" - <<'REMOTE'
set -eu
app="$HOME/Applications/Scrawl Parakeet.app"
mkdir -p "$HOME/Applications"
stage="$(mktemp -d "$HOME/Applications/.scrawl-install.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
/usr/bin/tar -xf - -C "$stage"
scrawl_install_bundle "$stage/Scrawl Parakeet.app" "$app"
open "$app"
REMOTE
)"
# Run the EXIT cleanup in Bash even when the login shell is zsh. Keep stdin for the archive.
printf -v REMOTE_COMMAND '/bin/bash -c %q' "$REMOTE_INSTALL"
/usr/bin/tar -cf - -C "${HOME}/Applications" "${APP}" | ssh -- "${HOST}" "$REMOTE_COMMAND"
