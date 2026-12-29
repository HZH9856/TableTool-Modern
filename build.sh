#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source Tools/core.sh
# Stage in a fresh bundle so no stale resources or debug symbols are signed.
bundleDir=$(mktemp -d "$build/bundle.XXXXXX")
app="$bundleDir/Table Tool Modern.app"
contents="$app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
cp Resources/Info.plist "$contents/Info.plist"
cp Resources/{AppIcon.icns,NOTICE.txt} "$contents/Resources/"
for lang in en zh-Hans; do
  dest="$contents/Resources/$lang.lproj"
  mkdir -p "$dest"
  cat "Resources/$lang.lproj/Localizable.strings" "$core/Resources/$lang.lproj/Localizable.strings" > "$dest/Localizable.strings"
  plutil -lint "$dest/Localizable.strings"
done
flags=(-O -whole-module-optimization)
if [[ ${1:-} == debug ]]; then flags=(-Onone -D DEVELOPMENT); fi
"${swift[@]}" "${flags[@]}" -swift-version 6 -warnings-as-errors -I "$build" -module-name TableTool App/*.swift "$build/CSVCore.o" -o "$contents/MacOS/TableTool"
plutil -lint "$contents/Info.plist" Resources/TableTool.entitlements
codesign --force --sign - --options runtime --timestamp=none --entitlements Resources/TableTool.entitlements "$app"
codesign --verify --deep --strict --verbose=2 "$app"
file "$contents/MacOS/TableTool"
if [[ -d "$build/Table Tool Modern.app" ]]; then
    mv "$build/Table Tool Modern.app" "$bundleDir/Previous.bundle-backup"
fi
mv "$app" "$build/Table Tool Modern.app"
rmdir "$bundleDir" 2>/dev/null || true
echo "$build/Table Tool Modern.app"
