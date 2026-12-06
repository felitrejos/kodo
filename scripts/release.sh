#!/bin/zsh
# Builds Kodo.app, signs it with the Kodo Code Signing identity from the keychain given, and
# packages it into build/Kodo-<version>.dmg, a drag-to-install disk image.
#
# Every release is signed by the same self-signed certificate, so macOS treats each update
# as the same app and keeps its microphone and audio capture permissions. The app isn't
# notarized, so macOS asks before the first launch.
#
#     scripts/release.sh <keychain>
set -euo pipefail

keychain=$1
cd "$(dirname "$0")/.."
./scripts/build-app.sh

app=build/Kodo.app
sign() { codesign --force --sign "Kodo Code Signing" --keychain "$keychain" --options runtime --timestamp=none "$@"; }
sign "$app/Contents/Resources/Kodo.driver"
sign --entitlements Controls/KodoControls.entitlements "$app/Contents/PlugIns/KodoControls.appex"
sign --entitlements Resources/Kodo.entitlements "$app"
codesign --verify --strict --deep -R "=$(cat scripts/app.requirement)" "$app"

version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Contents/Info.plist")
dmg="build/Kodo-$version.dmg"
staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
cp -R "$app" "$staging/"
ln -s /Applications "$staging/Applications"
rm -f "$dmg"
hdiutil create -volname Kodo -srcfolder "$staging" -format UDZO -ov "$dmg" >/dev/null

echo "Built $dmg"
