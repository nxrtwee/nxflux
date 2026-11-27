#!/usr/bin/env bash
set -euo pipefail

# Build an unsigned arm64 IPA. Works on macOS (xcrun SDK) and Linux (Theos SDK).
#   SDK=/path/to/iPhoneOS.sdk ./build.sh
#   BID=com.you.tendiex ./build.sh

ROOT="$(cd "$(dirname "$0")" && pwd)"
if [ -z "${SDK:-}" ]; then
    if [ -d /opt/theos/sdks/iPhoneOS14.5.sdk ]; then
        SDK="/opt/theos/sdks/iPhoneOS14.5.sdk"
    elif command -v xcrun >/dev/null 2>&1; then
        SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
    else
        SDK="/opt/theos/sdks/iPhoneOS14.5.sdk"
    fi
fi
APP_NAME="Tendiex"
VERSION="0.1.0"
BID="${BID:-com.tendiex.app}"
BUILD="$ROOT/build"
APP="$BUILD/Payload/$APP_NAME.app"

echo "[*] SDK: $SDK"
[ -d "$SDK" ] || { echo "[!] SDK missing"; exit 1; }

rm -rf "$BUILD/Payload"
mkdir -p "$APP"

echo "[*] compiling..."
LINKER_FLAGS=()
if [ "$(uname -s)" = "Linux" ]; then
    LINKER_FLAGS=(-fuse-ld=lld)
fi
clang \
    -target arm64-apple-ios14.0 \
    -isysroot "$SDK" \
    ${LINKER_FLAGS[@]+"${LINKER_FLAGS[@]}"} \
    -fobjc-arc -fblocks -O2 \
    -Wall -Wno-unused-parameter -Wno-deprecated-declarations \
    -framework UIKit \
    -framework Foundation \
    -framework CoreFoundation \
    -framework CoreGraphics \
    -framework WebKit \
    -L"$SDK/usr/lib" -lz \
    "$ROOT/src/main.m" \
    "$ROOT/src/AppDelegate.m" \
    "$ROOT/src/SceneDelegate.m" \
    "$ROOT/src/RootTabBarController.m" \
    "$ROOT/src/TXUI.m" \
    "$ROOT/src/core/BQCore.m" \
    "$ROOT/src/core/TXZip.m" \
    "$ROOT/src/core/TXConvert.m" \
    "$ROOT/src/core/TXPassthm.m" \
    "$ROOT/src/ui/WallpapersVC.m" \
    "$ROOT/src/ui/PasscodeVC.m" \
    "$ROOT/src/ui/SettingsVC.m" \
    -o "$APP/$APP_NAME"

cp "$ROOT/src/Info.plist" "$APP/Info.plist"
python3 - "$APP/Info.plist" "$BID" "$APP_NAME" <<'PY'
import plistlib
import sys

path, bundle_id, name = sys.argv[1:]
with open(path, "rb") as source:
    info = plistlib.load(source)
info["CFBundleIdentifier"] = bundle_id
info["CFBundleExecutable"] = name
info["CFBundleName"] = name
with open(path, "wb") as target:
    plistlib.dump(info, target, fmt=plistlib.FMT_XML, sort_keys=False)
PY
cp "$ROOT/src/respring.html" "$APP/respring.html"
if [ -f "$ROOT/src/AppIcon.png" ]; then
    cp "$ROOT/src/AppIcon.png" "$APP/AppIcon.png"
fi
for localization in "$ROOT"/src/*.lproj; do
    [ -d "$localization" ] || continue
    cp -R "$localization" "$APP/"
done

echo "[*] packing..."
(cd "$BUILD" && zip -qry "Tendiex-$VERSION.ipa" Payload)
echo "[*] done: $BUILD/Tendiex-$VERSION.ipa"
