#!/bin/bash
# Wrap AutoClicker.dylib into a .deb for jailbroken devices (MobileSubstrate-style injection).
# Usage: bash package-deb.sh [rootful|rootless]     (default: rootless)
# Env:   BUNDLE_IDS="com.a.b com.c.d"  restricts injection (overrides bundles.txt); default is all UIKit apps
#        PKG_VERSION (default 1.0.0), PKG_ID (default com.autoclick.vibecode)
set -euo pipefail
cd "$(dirname "$0")"

SCHEME="${1:-rootless}"
PKG_ID="${PKG_ID:-com.autoclick.vibecode}"
PKG_VERSION="${PKG_VERSION:-1.0.0}"
DYLIB="AutoClicker.dylib"

[ -f "$DYLIB" ] || { echo "error: $DYLIB not found, run build.sh first" >&2; exit 1; }

case "$SCHEME" in
  rootful)  PREFIX="";        ARCH="iphoneos-arm" ;;
  rootless) PREFIX="/var/jb"; ARCH="iphoneos-arm64" ;;
  *) echo "error: scheme must be rootful or rootless" >&2; exit 1 ;;
esac

if [ -n "${BUNDLE_IDS:-}" ]; then
  IDS=$(echo "$BUNDLE_IDS" | tr ', ' '\n\n')
else
  IDS=$(grep -v '^[[:space:]]*#' bundles.txt 2>/dev/null || true)
fi
IDS=$(echo "$IDS" | sed '/^[[:space:]]*$/d')
# Default: every UIKit app (any game). AutoClicker.m skips com.apple.* processes itself.
[ -n "$IDS" ] || IDS="com.apple.UIKit"

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
DEST="$STAGE$PREFIX/Library/MobileSubstrate/DynamicLibraries"
mkdir -p "$DEST" "$STAGE/DEBIAN"

cp "$DYLIB" "$DEST/AutoClicker.dylib"
chmod 755 "$DEST/AutoClicker.dylib"

{
  echo '<?xml version="1.0" encoding="UTF-8"?>'
  echo '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">'
  echo '<plist version="1.0"><dict><key>Filter</key><dict><key>Bundles</key><array>'
  echo "$IDS" | while read -r id; do echo "<string>$id</string>"; done
  echo '</array></dict></dict></plist>'
} > "$DEST/AutoClicker.plist"

cat > "$STAGE/DEBIAN/control" <<CTL
Package: $PKG_ID
Name: AutoClicker
Version: $PKG_VERSION
Architecture: $ARCH
Description: In-process multi-target auto tapper with floating AC button
Maintainer: autoclick-vibecode
Section: Tweaks
Depends: mobilesubstrate
CTL

OUT="${PKG_ID}_${PKG_VERSION}_${ARCH}.deb"
# gzip is the compression every jailbreak dpkg understands; root-owner-group avoids host uid/gid in the archive.
COPYFILE_DISABLE=1 dpkg-deb --root-owner-group -Zgzip -b "$STAGE" "$OUT"
echo "Built $OUT"
