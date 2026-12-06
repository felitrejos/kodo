#!/bin/zsh
# Builds build/Kodo.app from project.yml: the app, its Sound output driver and its Control
# Center control, for Apple silicon and Intel. Pass --install to copy it to /Applications.
#
# A local build is signed ad hoc, so macOS asks for the microphone and audio capture
# permissions again after each rebuild. Releases are signed by scripts/release.sh.
set -euo pipefail

cd "$(dirname "$0")/.."
xcodegen generate --quiet
xcodebuild -quiet -project Kodo.xcodeproj -scheme Kodo -configuration Release \
    -derivedDataPath build/xcode -destination 'generic/platform=macOS' build

rm -rf build/Kodo.app
cp -R build/xcode/Build/Products/Release/Kodo.app build/Kodo.app

if [[ "${1:-}" == "--install" ]]; then
    rm -rf /Applications/Kodo.app
    cp -R build/Kodo.app /Applications/
    echo "Installed /Applications/Kodo.app"
else
    echo "Built build/Kodo.app"
fi
