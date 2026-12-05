#!/bin/bash
set -euo pipefail

source "$(dirname "$0")/toolchain.sh"
cd "$project"
prepare_yams
xcrun swiftc "${swift_flags[@]}" -parse-as-library -O -whole-module-optimization \
    Sources/OvertoneCore/*.swift Sources/Overtone/*.swift -o "$build/Overtone"
mkdir -p "$project/dist"
staging="$(mktemp -d "$project/dist/.overtone.XXXXXX")"
trap 'rm -rf "$staging"' EXIT
bundle="$staging/Overtone.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
install -m 755 "$build/Overtone" "$bundle/Contents/MacOS/Overtone"
install -m 644 Resources/Info.plist "$bundle/Contents/Info.plist"
install -m 644 Resources/Playback.js "$bundle/Contents/Resources/Playback.js"
if [[ -f Resources/Overtone.icns ]]; then
    install -m 644 Resources/Overtone.icns "$bundle/Contents/Resources/Overtone.icns"
fi
if [[ -f "$yams_source/LICENSE" ]]; then
    install -m 644 "$yams_source/LICENSE" "$bundle/Contents/Resources/Yams-LICENSE.txt"
fi

# A locally built app uses the current machine's signing identity when supplied.
codesign --force --sign "${OVERTONE_SIGNING_IDENTITY:--}" \
    --entitlements Resources/Entitlements.plist "$bundle"
codesign --verify --strict "$bundle"

if [[ -d "$project/dist/Overtone.app" ]]; then
    mv "$project/dist/Overtone.app" "$staging/previous.app"
fi
mv "$bundle" "$project/dist/Overtone.app"
printf '%s\n' "$project/dist/Overtone.app"
