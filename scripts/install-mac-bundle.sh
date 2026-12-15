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

# Use the Mac's built-in JavaScript bridge so the receiving Mac needs no compiler.
# renamex_np swaps whole directories, or refuses to overwrite a newly occupied path.
scrawl_move_bundle() {
  /usr/bin/osascript -l JavaScript -e '
    function run(args) {
      ObjC.bindFunction("renamex_np", ["int", ["string", "string", "unsigned int"]])
      const RENAME_SWAP = 2, RENAME_EXCL = 4
      if ($.renamex_np(args[0], args[1], args[2] === "swap" ? RENAME_SWAP : RENAME_EXCL) !== 0)
        throw Error("Could not move the app in one step. Check folder permissions and volume support.")
    }
  ' "$1" "$2" "$3"
}

scrawl_install_bundle() {
  local bundle="$1" target="$2" suffix info requirement mode=create
  codesign --verify --deep --strict "$bundle"
  test "$(plutil -extract CFBundleIdentifier raw "$bundle/Contents/Info.plist")" = com.github.chountalas.scrawl
  scrawl_check_destination "$target"
  if [ -d "$target" ]; then
    mode=swap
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
  scrawl_move_bundle "$bundle" "$target" "$mode"
  # The old copy stays in staging until the installed signature passes.
  if ! codesign --verify --deep --strict "$target"; then
    if ! scrawl_move_bundle "$target" "$bundle" "$mode"; then
      trap - EXIT
      echo "Could not undo the install. Kept the staging folder at $(dirname "$bundle")." >&2
    fi
    return 1
  fi
}
