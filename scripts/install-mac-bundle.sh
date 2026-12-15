# Shared by the local installer and the shell running on the destination Mac.
scrawl_check_destination() {
  local target="$1" installed
  if [ -e "$target" ] || [ -L "$target" ]; then
    installed="$(plutil -extract CFBundleIdentifier raw "$target/Contents/Info.plist" 2>/dev/null || true)"
    if [ -L "$target" ] || [ "$installed" != com.github.chountalas.scrawl ]; then
      echo "Refusing to replace a different app at $target" >&2
      return 1
    fi
    if /usr/sbin/lsof -t "$target/Contents/MacOS/scrawl" >/dev/null 2>&1; then
      echo "Quit Scrawl Parakeet and run this again." >&2
      return 1
    fi
  fi
}

scrawl_install_bundle() {
  local bundle="$1" target="$2" suffix info requirement
  codesign --verify --deep --strict "$bundle"
  test "$(plutil -extract CFBundleIdentifier raw "$bundle/Contents/Info.plist")" = com.github.chountalas.scrawl
  scrawl_check_destination "$target"
  if [ -d "$target" ]; then
    # Preserve the identity macOS uses for privacy permissions, including the helpers.
    # Ad hoc signatures are tied to one build and may be upgraded to a stable identity.
    for suffix in "" /Contents/MacOS/scrawl-helper /Contents/MacOS/scrawl-parakeet; do
      info="$(codesign -dvv -r- "$target$suffix" 2>&1)"
      if printf '%s\n' "$info" | grep -q '^Signature=adhoc$'; then continue; fi
      requirement="$(printf '%s\n' "$info" | sed -n 's/^designated => //p')"
      if [ -z "$requirement" ] || ! codesign --verify -R "=$requirement" "$bundle$suffix"; then
        echo "The replacement signature does not match $target$suffix. Kept the installed app." >&2
        return 1
      fi
    done
  fi
  /usr/bin/ditto "$bundle" "$target"
  codesign --verify --deep --strict "$target"
}
