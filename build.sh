#!/bin/sh
# Checks, builds and installs Time Zones to ~/Applications, and leaves no build files behind.
set -eu
cd "$(dirname "$0")"

TEAM=$(security find-certificate -c "Apple Development" -p | openssl x509 -noout -subject | sed -E 's/.*OU ?= ?([A-Z0-9]+).*/\1/')
BUILD=$(mktemp -d)
trap 'rm -rf "$BUILD" TimeZones.xcodeproj' EXIT
export TMPDIR="$BUILD" # keeps every temporary file inside the folder that is deleted

swiftc -parse-as-library Shared/Cities.swift Shared/Clock.swift Shared/Sun.swift check.swift -o "$BUILD/check" -module-cache-path "$BUILD/modules"
"$BUILD/check"

xcodegen -q
# xcodebuild is noisy even when it succeeds, so its output is shown only on failure.
# A new version number on every build makes macOS re-read the widget instead of using its cached copy.
xcodebuild -project TimeZones.xcodeproj -scheme TimeZones -configuration Release \
  -derivedDataPath "$BUILD" DEVELOPMENT_TEAM="$TEAM" CURRENT_PROJECT_VERSION="$(date +%Y%m%d%H%M%S)" -quiet build >"$BUILD/log" 2>&1 || { cat "$BUILD/log"; exit 1; }

APP="$HOME/Applications/Time Zones.app"
pkill -x "Time Zones" || true
rm -rf "$APP"
# Stopped only once its files are gone: macOS restarts a placed widget at once, and an old copy
# restarted from the old files would answer for the new build (wrong list of sizes, old look).
pkill -x TimeZonesWidget || true
cp -R "$BUILD/Build/Products/Release/Time Zones.app" "$APP"
open "$APP" # launching once registers the widget with macOS
sleep 2
pluginkit -m -v -i local.timezones.widget | grep -q "$APP" || echo "warning: macOS has not registered the widget from $APP"
echo "installed: $APP ($(du -sh "$APP" | cut -f1))"
