#!/bin/bash
# Builds FiberHomeCPEManager.app, signs it with the local ad-hoc identity,
# and (unless --build-only) launches the result.
set -euo pipefail
cd "$(dirname "$0")/.."

# The active CLT ships an SDK newer than the installed Swift if SDKROOT is not pinned.
# 26.5 is the newest SDK whose Swift interface matches the installed compiler.
pinned_sdk=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
if [[ -z "${SDKROOT:-}" ]]; then
  if [[ -d "$pinned_sdk" ]]; then
    export SDKROOT="$pinned_sdk"
  else
    export SDKROOT="$(xcrun --show-sdk-path)"
  fi
elif [[ -d "$pinned_sdk" ]] && [[ "$SDKROOT" == "/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk" || "$SDKROOT" == "/Library/Developer/CommandLineTools/SDKs/MacOSX27.sdk" || "$SDKROOT" == "/Library/Developer/CommandLineTools/SDKs/MacOSX27.0.sdk" ]]; then
  export SDKROOT="$pinned_sdk"
fi
# Builder caches must live inside the workspace: the user-level SwiftPM caches are not
# writable from the sandbox this project is developed in.
export TMPDIR="${TMPDIR:-$PWD/.build/tmp}"
mkdir -p .build/tmp .build/mcache
export CLANG_MODULE_CACHE_PATH="$PWD/.build/mcache"
export SWIFT_MODULE_CACHE_PATH="$PWD/.build/mcache"

swift build --disable-sandbox --scratch-path .build --sdk "$SDKROOT" --arch arm64 --product FiberHomeCPEManager
bin="$(swift build --disable-sandbox --scratch-path .build --sdk "$SDKROOT" --arch arm64 --show-bin-path)"

app="$PWD/build/FiberHomeCPEManager.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"

cp "$bin/FiberHomeCPEManager" "$app/Contents/MacOS/FiberHomeCPEManager"
cp Packaging/Info.plist "$app/Contents/Info.plist"
cp Packaging/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
for resource in "$bin"/*.bundle; do
  [[ -d "$resource" ]] && cp -R "$resource" "$app/Contents/Resources/"
done

codesign --force --sign - --options runtime --entitlements Packaging/FiberHomeCPEManager.entitlements --timestamp=none "$app"
codesign --verify --strict --deep "$app"

/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
  -f "$app" >/dev/null 2>&1 || true

if [[ "${1:-}" != "--build-only" ]]; then
  pkill -x FiberHomeCPEManager || true
  sleep 0.5
  open -n "$app"
fi
