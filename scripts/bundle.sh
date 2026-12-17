#!/usr/bin/env bash
# Builds "dist/RoomyBar.app", an Apple silicon binary. With --install, copies it to /Applications and starts it.
# On its first run the app adds itself to Login Items, so it starts after every restart.
set -euo pipefail
cd "$(dirname "$0")/.."

name="RoomyBar"
app="dist/$name.app"
version=$(bun -e 'console.log((await Bun.file("package.json").json()).version ?? "0.1.0")')

build=(swift build --package-path apps/app -c release --arch arm64 -Xswiftc -Osize)
"${build[@]}" >&2
bin=$("${build[@]}" --show-bin-path)/RoomyBar
[ "$(lipo -archs "$bin")" = "arm64" ] || { echo "bundle: $bin is not arm64 only" >&2; exit 1; }

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
[ -f apps/app/assets/Assets.car ] && [ -f apps/app/assets/AppIcon.icns ] || scripts/icon.sh >&2
cp apps/app/assets/Assets.car "$app/Contents/Resources/Assets.car"
cp apps/app/assets/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
cp -R apps/app/assets/Localizations/*.lproj "$app/Contents/Resources/"
cp "$bin" "$app/Contents/MacOS/$name"
# Crash logs symbolicate against the dSYM, so the shipped binary can drop every symbol it does not export.
dsymutil "$bin" -o "apps/app/.build/$name.dSYM" 2>/dev/null
strip -S -x -T "$app/Contents/MacOS/$name"

cat >"$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>$name</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleDisplayName</key><string>$name</string>
  <key>CFBundleIdentifier</key><string>me.arianpradana.roomybar</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIconName</key><string>AppIcon</string>
  <key>CFBundleExecutable</key><string>$name</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>LSMinimumSystemVersion</key><string>27.0</string>
  <key>LSUIElement</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHumanReadableCopyright</key><string>© 2026 Arian Pradana · arianpradana.me</string>
</dict>
</plist>
PLIST

# Ad-hoc signature. Enough for this Mac; another Mac needs a Developer ID and notarization.
# The hardened runtime stops another process from loading code into the app, such as through DYLD_INSERT_LIBRARIES.
# A stable identity keeps privacy grants, such as Accessibility or Location, across rebuilds; an ad hoc
# signature changes the code identity on every build. Developer ID comes first, as the release builds use it.
ids=$(security find-identity -v -p codesigning 2>/dev/null || true)
identity=$(awk '/Developer ID Application/ { print $2; exit }' <<<"$ids")
[ -n "$identity" ] || identity=$(awk '/Apple Development/ { print $2; exit }' <<<"$ids")
codesign --force --options runtime --timestamp=none --sign "${identity:--}" "$app"
codesign --verify --strict "$app"
signature=$(codesign --display --verbose "$app" 2>&1)
grep -q '^CodeDirectory .*flags=.*runtime' <<<"$signature" \
  || { echo "bundle: $app is not signed with the hardened runtime" >&2; exit 1; }
echo "built $app"

if [ "${1:-}" = "--install" ]; then
  pkill -x "$name" 2>/dev/null || true
  rm -rf "/Applications/$name.app"
  ditto "$app" "/Applications/$name.app"
  open "/Applications/$name.app"
  echo "installed /Applications/$name.app"
fi
