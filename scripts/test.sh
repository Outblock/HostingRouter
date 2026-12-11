#!/usr/bin/env bash
# Runs every test: the package on macOS (macros included), the package on an iOS simulator, and the example app's
# UI tests. `scripts/test.sh macos|ios|example` runs one part. SIMULATOR picks the device by name or UDID;
# otherwise the first available iPhone.
set -euo pipefail
cd "$(dirname "$0")/.."
part="${1:-all}"

simulator() {
  local devices
  devices="$(xcrun simctl list devices available)"
  if [[ -n "${SIMULATOR:-}" ]]; then
    grep -F -- "$SIMULATOR" <<<"$devices" | grep -oE '[0-9A-F-]{36}' | head -1
  else
    grep -E '^ +iPhone' <<<"$devices" | grep -oE '[0-9A-F-]{36}' | head -1
  fi
}

if [[ "$part" == all || "$part" == macos ]]; then
  swift test
fi

if [[ "$part" != macos ]]; then
  udid="$(simulator)"
  [[ -n "$udid" ]] || { echo "No iPhone simulator found: create one or set SIMULATOR." >&2; exit 1; }
  destination="platform=iOS Simulator,id=$udid"
fi

if [[ "$part" == all || "$part" == ios ]]; then
  # The macro tests load the compiler plugin, so they run on the host only.
  xcodebuild -clonedSourcePackagesDirPath "$HOME/Library/Developer/Xcode/SharedSourcePackages/saltylemon" test -scheme HostingRouter -destination "$destination" -only-testing:HostingRouterTests -quiet
fi

if [[ "$part" == all || "$part" == example ]]; then
  if command -v xcodegen >/dev/null; then (cd Example && xcodegen generate --quiet); fi
  xcodebuild -clonedSourcePackagesDirPath "$HOME/Library/Developer/Xcode/SharedSourcePackages/saltylemon" test -project Example/HostingRouterExample.xcodeproj -scheme HostingRouterExample \
    -destination "$destination" -quiet
fi
