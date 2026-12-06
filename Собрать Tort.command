#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
trap 'echo "Сборка остановлена. Пришлите вывод окна."; read -r -p "Return — закрыть " _ || true' ERR
if [[ "$(uname -s)" != Darwin || "$(uname -m)" != x86_64 ]]; then echo "Требуется Intel Mac."; exit 1; fi
mkdir -p build
TMP=$(mktemp -d "$(pwd)/build/.tort.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
APP="$TMP/Tort.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$TMP/Tort.iconset"
cp Info.plist "$APP/Contents/Info.plist"
/usr/bin/plutil -lint "$APP/Contents/Info.plist"
/usr/bin/xcrun swiftc -swift-version 5 -target x86_64-apple-macosx12.0 Icon.swift -o "$TMP/icon-generator"
"$TMP/icon-generator" "$TMP/Tort.iconset"
/usr/bin/iconutil -c icns "$TMP/Tort.iconset" -o "$APP/Contents/Resources/Tort.icns"
/usr/bin/xcrun swiftc -swift-version 5 -O -target x86_64-apple-macosx12.0 Core.swift main.swift -o "$APP/Contents/MacOS/Tort"
/usr/bin/codesign --force --sign - "$APP"
/usr/bin/codesign --verify --strict "$APP"
OUT="$(pwd)/build/Tort.app"
if [[ -e "$OUT" ]]; then mv "$OUT" "$(pwd)/build/Tort.backup.$(date +%Y%m%d-%H%M%S).app"; fi
mv "$APP" "$OUT"
echo "Готово: $OUT"
/usr/bin/open "$(pwd)/build"
read -r -p "Return — закрыть " _ || true
