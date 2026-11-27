#!/bin/bash
# Builds build/Mac-pleSEA.app and build/Mac-pleSEA.zip
# Needs Apple's Swift compiler (Xcode or the Command Line Tools)
set -e
cd "$(dirname "$0")/.."
VERSION="${VERSION:-1.0.0}"
OUT=build
APP="$OUT/Mac-pleSEA.app"
rm -rf "$OUT"; mkdir -p "$OUT"

# Universal binary: Apple Silicon is the target, Intel builds for completeness
for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -enable-bare-slash-regex -parse-as-library -target $arch-apple-macos14 Sources/*.swift -o "$OUT/Mac-pleSEA-$arch"
done
lipo -create "$OUT/Mac-pleSEA-arm64" "$OUT/Mac-pleSEA-x86_64" -output "$OUT/Mac-pleSEA"

# The icon is drawn by the app itself
"$OUT/Mac-pleSEA" --render-icon "$OUT/icon1024.png"
ICONSET="$OUT/AppIcon.iconset"; mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s "$OUT/icon1024.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  d=$((s * 2)); sips -z $d $d "$OUT/icon1024.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$OUT/AppIcon.icns"

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$OUT/Mac-pleSEA" "$APP/Contents/MacOS/"
cp "$OUT/AppIcon.icns" Resources/switch-graphics.sh "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Mac-pleSEA</string>
  <key>CFBundleDisplayName</key><string>Mac-pleSEA</string>
  <key>CFBundleIdentifier</key><string>io.github.macplesea</string>
  <key>CFBundleExecutable</key><string>Mac-pleSEA</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign -f -s - --deep "$APP" >/dev/null 2>&1
(cd "$OUT" && ditto -c -k --keepParent Mac-pleSEA.app Mac-pleSEA.zip)

# Drag-and-drop disk image: the app, a shortcut to Applications and a note on the first open
STAGE="$OUT/dmg"; mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cat > "$STAGE/If macOS blocks it.txt" <<'NOTE'
Mac-pleSEA is not notarized by Apple, so macOS blocks the first open.

1. Drag Mac-pleSEA into Applications
2. Open it once. macOS says it cannot verify the app. Press Done
3. Open System Settings, then Privacy & Security
4. Scroll to Security, find "Mac-pleSEA was blocked", press Open Anyway
5. Confirm with your password or Touch ID, then press Open Anyway again

After that it opens normally.

Or in Terminal:
xattr -dr com.apple.quarantine /Applications/Mac-pleSEA.app

Only do this for a copy downloaded from
https://github.com/Juneeee98/Mac-pleSEA/releases
NOTE
hdiutil create -quiet -volname "Mac-pleSEA" -srcfolder "$STAGE" -ov -format UDZO "$OUT/Mac-pleSEA.dmg"
rm -rf "$STAGE"
echo "Built $APP, $OUT/Mac-pleSEA.dmg and $OUT/Mac-pleSEA.zip"
