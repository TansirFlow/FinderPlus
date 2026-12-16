#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="FinderPlus"
RAW_VERSION="${VERSION:-0.1.0}"
VERSION="${RAW_VERSION#v}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
UPDATE_REPO="${UPDATE_REPO:-TansirFlow/FinderPlus}"
ARCHS="${ARCHS:-arm64 x86_64}"
MIN_MACOS="${MIN_MACOS:-13.0}"
PACKAGE="${PACKAGE:-1}"

DIST="$ROOT/dist"
APP="$DIST/$APP_NAME.app"
EXT="$APP/Contents/PlugIns/FinderPlusExt.appex"
BUILD="$ROOT/build"

rm -rf "$DIST" "$BUILD"
mkdir -p "$APP/Contents/MacOS" "$EXT/Contents/MacOS"

EXT_BINS=()
HOST_BINS=()
for arch in $ARCHS; do
  OUT="$BUILD/$arch"
  mkdir -p "$OUT"
  TARGET="$arch-apple-macos$MIN_MACOS"
  echo "==> Building $arch"
  xcrun swiftc -O -swift-version 5 -parse-as-library -target "$TARGET" \
    -framework Cocoa -framework FinderSync \
    -Xlinker -e -Xlinker _NSExtensionMain \
    "$ROOT/Sources/FinderSync.swift" \
    -o "$OUT/FinderPlusExt"
  xcrun swiftc -O -swift-version 5 -target "$TARGET" \
    -framework Cocoa \
    "$ROOT/Sources/main.swift" "$ROOT/Sources/UpdateChecker.swift" "$ROOT/Sources/SettingsWindow.swift" \
    -o "$OUT/FinderPlus"
  EXT_BINS+=("$OUT/FinderPlusExt")
  HOST_BINS+=("$OUT/FinderPlus")
done

xcrun lipo -create "${EXT_BINS[@]}" -output "$EXT/Contents/MacOS/FinderPlusExt"
xcrun lipo -create "${HOST_BINS[@]}" -output "$APP/Contents/MacOS/FinderPlus"

cp "$ROOT/Resources/Ext-Info.plist" "$EXT/Contents/Info.plist"
cp "$ROOT/Resources/Host-Info.plist" "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

for PLIST in "$APP/Contents/Info.plist" "$EXT/Contents/Info.plist"; do
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$PLIST"
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUMBER" "$PLIST"
done
/usr/libexec/PlistBuddy -c "Set :FPUpdateRepository $UPDATE_REPO" "$APP/Contents/Info.plist"

codesign --force --sign - --entitlements "$ROOT/Ext.entitlements" "$EXT"
codesign --force --sign - "$APP"

if [ "$PACKAGE" = "1" ]; then
  PKG_NAME="$APP_NAME-$VERSION.pkg"
  PKG_ROOT="$BUILD/pkgroot"
  COMPONENT_PKG="$BUILD/$APP_NAME-component.pkg"

  rm -rf "$PKG_ROOT"
  mkdir -p "$PKG_ROOT/Applications"
  ditto "$APP" "$PKG_ROOT/Applications/$APP_NAME.app"

  pkgbuild --root "$PKG_ROOT" \
    --identifier "com.tansor.finderplus.pkg" \
    --version "$VERSION" \
    --install-location / \
    --scripts "$ROOT/packaging/scripts" \
    "$COMPONENT_PKG"
  productbuild --package "$COMPONENT_PKG" "$DIST/$PKG_NAME"
  (
    cd "$DIST"
    shasum -a 256 "$PKG_NAME" > "$PKG_NAME.sha256"
  )
  echo "PACKAGE_OK $DIST/$PKG_NAME"
fi

echo "BUILD_OK $APP"
