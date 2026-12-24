#!/usr/bin/env bash
# Builds the computer app for every system into dist/. Usage: tools/package.sh [version]
set -euo pipefail
VERSION="${1:-dev}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/dist"
mkdir -p "$OUT"
cd "$ROOT/computer"
LD="-s -w -X main.version=$VERSION"

build() { # goos goarch output extra-ldflags
  echo "building $1/$2"
  CGO_ENABLED=0 GOOS="$1" GOARCH="$2" go build -trimpath -ldflags "$LD $4" -o "$3" .
}

# Windows: no console window.
build windows amd64 "$OUT/KeepMyPhotos-Windows.exe" "-H windowsgui"
build windows arm64 "$OUT/KeepMyPhotos-Windows-ARM.exe" "-H windowsgui"

# Linux.
build linux amd64 "$OUT/keepmyphotos-linux-x64" ""
build linux arm64 "$OUT/keepmyphotos-linux-arm64" ""

# macOS: one app that runs on Intel and Apple chips, without a Dock icon.
TMP="$(mktemp -d)"
build darwin amd64 "$TMP/amd64" ""
build darwin arm64 "$TMP/arm64" ""
APP="$TMP/Keep My Photos.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
if command -v lipo >/dev/null; then
  lipo -create -output "$APP/Contents/MacOS/KeepMyPhotos" "$TMP/amd64" "$TMP/arm64"
else
  # lipo is only on Macs: ship a small launcher that picks the right one.
  cp "$TMP/amd64" "$APP/Contents/MacOS/KeepMyPhotos-intel"
  cp "$TMP/arm64" "$APP/Contents/MacOS/KeepMyPhotos-arm"
  cat > "$APP/Contents/MacOS/KeepMyPhotos" <<'SH'
#!/bin/sh
DIR="$(cd "$(dirname "$0")" && pwd)"
if [ "$(uname -m)" = "arm64" ]; then exec "$DIR/KeepMyPhotos-arm" "$@"; fi
exec "$DIR/KeepMyPhotos-intel" "$@"
SH
fi
chmod +x "$APP/Contents/MacOS/"*
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Keep My Photos</string>
<key>CFBundleDisplayName</key><string>Keep My Photos</string>
<key>CFBundleIdentifier</key><string>org.keepmyphotos.computer</string>
<key>CFBundleVersion</key><string>${VERSION#v}</string>
<key>CFBundleShortVersionString</key><string>${VERSION#v}</string>
<key>CFBundleExecutable</key><string>KeepMyPhotos</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSMinimumSystemVersion</key><string>11.0</string>
<key>LSUIElement</key><true/>
<key>NSLocalNetworkUsageDescription</key><string>Phones on your home Wi-Fi send their photos to this computer.</string>
</dict></plist>
PLIST
(cd "$TMP" && rm -f "$OUT/KeepMyPhotos-Mac.zip" && zip -qry "$OUT/KeepMyPhotos-Mac.zip" "Keep My Photos.app")
rm -rf "$TMP"
(cd "$OUT" && sha256sum KeepMyPhotos-* keepmyphotos-linux-* > SHA256SUMS.txt 2>/dev/null || shasum -a 256 KeepMyPhotos-* keepmyphotos-linux-* > SHA256SUMS.txt)
ls -la "$OUT"
