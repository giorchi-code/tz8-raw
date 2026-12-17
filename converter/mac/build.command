#!/bin/bash
# Builds TZ8 Converter.app and the tz8dng command (Apple Silicon and Intel). Double-click it in the Finder.
# Needs Apple's command line developer tools (Xcode is not needed). The result goes to dist/.
set -e
cd "$(dirname "$0")/.."
if ! xcrun --find clang >/dev/null 2>&1; then
  echo "Apple's command line developer tools are missing: follow the window that appears, then run this again."
  xcode-select --install || true; exit 1
fi
OPT="-O2 -arch arm64 -arch x86_64 -mmacosx-version-min=11.0"; B=build-mac; APP="dist/TZ8 Converter.app"
mkdir -p "$B" "$APP/Contents/MacOS" "$APP/Contents/Resources"
echo "Building…"
xcrun clang $OPT -std=c99 -c core/tz8core.c -o "$B/tz8core.o"
xcrun clang $OPT -fobjc-arc -Wall mac/main.m "$B/tz8core.o" -framework Cocoa -o "$APP/Contents/MacOS/TZ8 Converter"
xcrun clang++ $OPT -std=c++17 cli/tz8dng.cpp "$B/tz8core.o" -o dist/tz8dng
cp mac/Info.plist "$APP/Contents/Info.plist"; cp mac/icon.icns "$APP/Contents/Resources/icon.icns"
printf 'APPL????' > "$APP/Contents/PkgInfo"
codesign --force --sign - "$APP"        # local ad-hoc signature, no identity: the app is not notarized
echo "Done: $(pwd)/$APP"
[ -n "$CI" ] || open -R "$APP"
