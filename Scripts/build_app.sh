#!/usr/bin/env zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

APP_NAME="KeyboardClean"
BUNDLE_ID="com.keyboardclean.proled"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/${APP_NAME}.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

if [[ ! -f "$ROOT_DIR/Resources/AppIcon.icns" ]]; then
    echo "==> Generating AppIcon.icns..."
    swift "$ROOT_DIR/Scripts/generate_icon.swift"
fi

echo "==> Building Release binary ($APP_NAME)..."
swift build -c release --product "$APP_NAME"
BIN_PATH="$(swift build -c release --show-bin-path)/$APP_NAME"

echo "==> Assembling ${APP_NAME}.app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
printf "APPL????" > "$CONTENTS_DIR/PkgInfo"

INSTALL_DIR="${INSTALL_DIR:-$HOME/Applications}"
INSTALL_APP="$INSTALL_DIR/${APP_NAME}.app"

SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/"/ {print $2; exit}')"

if [[ -n "$SIGN_IDENTITY" ]]; then
    echo "==> Signing ${APP_NAME}.app with certificate: $SIGN_IDENTITY..."
    codesign --force --deep --sign "$SIGN_IDENTITY" --identifier "$BUNDLE_ID" "$APP_BUNDLE"
else
    echo "==> Ad-hoc signing ${APP_NAME}.app ($BUNDLE_ID)..."
    codesign --force --deep --sign - --identifier "$BUNDLE_ID" "$APP_BUNDLE"
fi

echo "==> Installing copy to $INSTALL_APP..."
mkdir -p "$INSTALL_DIR"
rm -rf "$INSTALL_APP"
ditto "$APP_BUNDLE" "$INSTALL_APP"
codesign --verify --deep --strict "$INSTALL_APP"

if [[ -z "$SIGN_IDENTITY" ]]; then
    echo "==> Resetting stale ad-hoc Accessibility TCC hash for $BUNDLE_ID..."
    tccutil reset Accessibility "$BUNDLE_ID" >/dev/null 2>&1 || true
fi

echo "==> Done!"
echo "    Dist bundle:      $APP_BUNDLE"
echo "    Installed bundle: $INSTALL_APP"
