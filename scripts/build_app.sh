#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="MacDiskReport"
APP_BUNDLE="$ROOT_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

cd "$ROOT_DIR"

SWIFT_BIN="$(command -v swift || echo /Library/Developer/CommandLineTools/usr/bin/swift)"
if [[ -x "/Library/Developer/CommandLineTools/usr/bin/swift" ]] && [[ -z "${DEVELOPER_DIR:-}" ]]; then
    export DEVELOPER_DIR="/Library/Developer/CommandLineTools"
    SWIFT_BIN="/Library/Developer/CommandLineTools/usr/bin/swift"
fi

echo "==> Compilation Release de $APP_NAME..."
"$SWIFT_BIN" build -c release --disable-sandbox

BIN_PATH="$("$SWIFT_BIN" build -c release --disable-sandbox --show-bin-path)/$APP_NAME"
if [[ ! -f "$BIN_PATH" ]]; then
    echo "Erreur : binaire introuvable à $BIN_PATH" >&2
    exit 1
fi

echo "==> Création du bundle $APP_NAME.app..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"

# Génération de l'icône .icns
"$SWIFT_BIN" "$ROOT_DIR/scripts/generate_icon.swift" "$RESOURCES_DIR/AppIcon.icns"

cat > "$CONTENTS_DIR/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>fr</string>
    <key>CFBundleExecutable</key>
    <string>MacDiskReport</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.local.macdiskreport</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>MacDiskReport</string>
    <key>CFBundleDisplayName</key>
    <string>MacDiskReport</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>NSDesktopFolderUsageDescription</key>
    <string>MacDiskReport a besoin d'accéder au Bureau pour mesurer l'espace disque utilisé.</string>
    <key>NSDocumentsFolderUsageDescription</key>
    <string>MacDiskReport a besoin d'accéder à vos Documents pour mesurer l'espace disque utilisé.</string>
    <key>NSDownloadsFolderUsageDescription</key>
    <string>MacDiskReport a besoin d'accéder à vos Téléchargements pour mesurer l'espace disque utilisé.</string>
    <key>NSRemovableVolumesUsageDescription</key>
    <string>MacDiskReport a besoin d'accéder aux volumes externes pour mesurer leur espace disque.</string>
</dict>
</plist>
EOF

echo "==> Signature ad-hoc locale..."
codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null 2>&1 || true

echo "==> Terminé ! Application prête : $APP_BUNDLE"
