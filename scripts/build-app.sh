#!/bin/zsh
# Builds ArtFramer.app and the artframe command into dist/.
#
#   scripts/build-app.sh            build only
#   scripts/build-app.sh --install  build, then install:
#       - ArtFramer.app into $APP_DIR (default ~/Applications)
#       - artframe      into $BIN_DIR (default /opt/homebrew/bin)
set -euo pipefail
cd "${0:A:h}/.."

VERSION=$(sed -n 's/.*version = "\(.*\)".*/\1/p' Sources/FramerCore/FramerCore.swift)
DIST=dist
APP="$DIST/ArtFramer.app"
ICON_WORK=.build/icon

echo "→ Building (release)…"
swift build -c release --product ArtFramer
swift build -c release --product artframe
BIN=$(swift build -c release --show-bin-path)

echo "→ Icon…"
if [[ ! -f "$ICON_WORK/AppIcon.icns" || scripts/make-icon.swift -nt "$ICON_WORK/AppIcon.icns" ]]; then
    rm -rf "$ICON_WORK"
    mkdir -p "$ICON_WORK/AppIcon.iconset"
    swift scripts/make-icon.swift "$ICON_WORK/icon-1024.png"
    for s in 16 32 128 256 512; do
        sips -z $s $s "$ICON_WORK/icon-1024.png" --out "$ICON_WORK/AppIcon.iconset/icon_${s}x${s}.png" >/dev/null
        sips -z $((s * 2)) $((s * 2)) "$ICON_WORK/icon-1024.png" --out "$ICON_WORK/AppIcon.iconset/icon_${s}x${s}@2x.png" >/dev/null
    done
    iconutil -c icns "$ICON_WORK/AppIcon.iconset" -o "$ICON_WORK/AppIcon.icns"
fi

echo "→ Bundle $APP (version $VERSION)…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/en.lproj" "$APP/Contents/Resources/fr.lproj"
# Empty localization folders: they tell macOS which languages the app supports.
touch "$APP/Contents/Resources/en.lproj/InfoPlist.strings" "$APP/Contents/Resources/fr.lproj/InfoPlist.strings"
cp "$BIN/ArtFramer" "$APP/Contents/MacOS/ArtFramer"
cp "$ICON_WORK/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Art Framer</string>
    <key>CFBundleDisplayName</key><string>Art Framer</string>
    <key>CFBundleIdentifier</key><string>local.artframer</string>
    <key>CFBundleExecutable</key><string>ArtFramer</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$VERSION</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleLocalizations</key><array><string>en</string><string>fr</string></array>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.graphics-design</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key><string>Image</string>
            <key>CFBundleTypeRole</key><string>Viewer</string>
            <key>LSHandlerRank</key><string>Alternate</string>
            <key>LSItemContentTypes</key><array><string>public.image</string></array>
        </dict>
        <dict>
            <key>CFBundleTypeName</key><string>JSON Preset</string>
            <key>CFBundleTypeRole</key><string>Viewer</string>
            <key>LSHandlerRank</key><string>Alternate</string>
            <key>LSItemContentTypes</key><array><string>public.json</string></array>
        </dict>
    </array>
</dict>
</plist>
PLIST
codesign --force --sign - "$APP" >/dev/null 2>&1
cp "$BIN/artframe" "$DIST/artframe"

echo "✓ $APP"
echo "✓ $DIST/artframe"

if [[ "${1:-}" == "--install" ]]; then
    APP_DIR=${APP_DIR:-$HOME/Applications}
    BIN_DIR=${BIN_DIR:-/opt/homebrew/bin}
    INSTALLED_EXEC="$APP_DIR/ArtFramer.app/Contents/MacOS/ArtFramer"

    # Quit the installed app if it is running (it is relaunched after the update).
    WAS_RUNNING=0
    if pgrep -f "$INSTALLED_EXEC" >/dev/null; then
        WAS_RUNNING=1
        echo "→ Quitting the running app…"
        pkill -TERM -f "$INSTALLED_EXEC" || true
        for _ in {1..50}; do
            pgrep -f "$INSTALLED_EXEC" >/dev/null || break
            sleep 0.1
        done
        if pgrep -f "$INSTALLED_EXEC" >/dev/null; then
            echo "✗ The app did not quit: quit it, then run the installation again." >&2
            exit 1
        fi
    fi

    mkdir -p "$APP_DIR"
    rm -rf "$APP_DIR/ArtFramer.app"
    cp -R "$APP" "$APP_DIR/"
    cp "$DIST/artframe" "$BIN_DIR/artframe"
    echo "✓ installed: $APP_DIR/ArtFramer.app and $BIN_DIR/artframe"

    if (( WAS_RUNNING )); then
        echo "→ Relaunching the app…"
        open "$APP_DIR/ArtFramer.app"
    fi
fi
