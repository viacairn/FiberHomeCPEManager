#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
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
export TMPDIR="${TMPDIR:-$PWD/.build/tmp}"
mkdir -p .build/tmp .build/mcache
export CLANG_MODULE_CACHE_PATH="$PWD/.build/mcache"
export SWIFT_MODULE_CACHE_PATH="$PWD/.build/mcache"
plugin="$(xcode-select -p)/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib"
if [[ -f "$plugin" ]]; then
 swift test --disable-sandbox --scratch-path .build --sdk "$SDKROOT" -Xswiftc -load-plugin-library -Xswiftc "$plugin" "$@"
else
 swift test --disable-sandbox --scratch-path .build --sdk "$SDKROOT" "$@"
fi
