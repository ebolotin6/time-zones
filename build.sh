#!/bin/sh
# Checks, builds and installs Time Zones to ~/Applications, and leaves no build files behind.
set -eu
cd "$(dirname "$0")"

TEAM=$(security find-certificate -c "Apple Development" -p | openssl x509 -noout -subject | sed -E 's/.*OU ?= ?([A-Z0-9]+).*/\1/')
BUILD=$(mktemp -d)
trap 'rm -rf "$BUILD" TimeZones.xcodeproj' EXIT
export TMPDIR="$BUILD" # keeps every temporary file inside the folder that is deleted

swiftc -parse-as-library Shared/Cities.swift Shared/Clock.swift Shared/Sun.swift check.swift -target "$(uname -m)-apple-macos14.0" -o "$BUILD/check" -module-cache-path "$BUILD/modules"
"$BUILD/check"

xcodegen -q
APP="$HOME/Applications/Time Zones.app"
# Built and installed twice: macOS asks the copy of the widget that is already running what a new
# build offers (its sizes, name and description), so after one pass it still lists the old build's.
# The first pass puts the new code in place; the second makes macOS ask it.
for pass in 1 2; do
  # xcodebuild is noisy even when it succeeds, so its output is shown only on failure.
  # A new version number on every build makes macOS re-read the widget instead of using its cached copy.
  xcodebuild -project TimeZones.xcodeproj -scheme TimeZones -configuration Release \
    -derivedDataPath "$BUILD" DEVELOPMENT_TEAM="$TEAM" CURRENT_PROJECT_VERSION="$(date +%Y%m%d%H%M%S)" -quiet build >"$BUILD/log" 2>&1 || { cat "$BUILD/log"; exit 1; }
  pkill -x "Time Zones" || true
  rm -rf "$APP"
  pkill -x TimeZonesWidget || true # after its files are gone, or macOS restarts the old widget at once
  cp -R "$BUILD/Build/Products/Release/Time Zones.app" "$APP"
  # Registers the widget with macOS without opening the app's window.
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP"
  sleep 2
done
pluginkit -m -v -i local.timezones.widget | grep -q "$APP" || echo "warning: macOS has not registered the widget from $APP"
echo "installed: $APP ($(du -sh "$APP" | cut -f1))"
