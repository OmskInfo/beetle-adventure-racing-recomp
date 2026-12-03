#!/bin/bash
# Builds a personal "Beetle Adventure Racing.app" from a finished macOS build (docs/BUILD_MACOS.md).
#
# The app runs without a Terminal window. Settings, saves and the cached ROM stay in
# ~/Library/Application Support/beetle-adventure-racing-recomp, outside the app, so rebuilding or
# replacing the app keeps them. The game's output goes to
# ~/Library/Logs/beetle-adventure-racing-recomp/game.log.
#
# The app contains game code recompiled from your ROM: keep it for yourself and do not share or
# publish it.
#
# Usage (from the repository root):
#   scripts/macos-make-app.sh [--build DIR] [--output DIR] [--install]
#     --build DIR   build folder (default build-macos)
#     --output DIR  where to create the app (default .local)
#     --install     also copy the app to /Applications
#
# Layout, and why each file goes where it does:
#   Contents/MacOS/beetle-adventure-racing-recomp   the game (its rpath is @executable_path/lib)
#   Contents/MacOS/lib/SDL2.framework               found through that rpath
#   Contents/MacOS/BeetleAdventureRacing            launcher script (CFBundleExecutable)
#   Contents/Resources/assets/                      recompui loads fonts, stylesheets and icons from
#                                                   [NSBundle mainBundle].resourcePath + "/assets"
#   Contents/Resources/gamecontrollerdb.txt         SDL_GetBasePath() is Contents/Resources in an app
set -euo pipefail

BUILD="build-macos"
OUTPUT=".local"
INSTALL=0
while [ $# -gt 0 ]; do
    case "$1" in
        --build) BUILD="$2"; shift 2 ;;
        --output) OUTPUT="$2"; shift 2 ;;
        --install) INSTALL=1; shift ;;
        *) echo "Unknown option: $1" >&2; exit 2 ;;
    esac
done

NAME="Beetle Adventure Racing"
EXE="beetle-adventure-racing-recomp"
LAUNCHER="BeetleAdventureRacing"
GAME="$BUILD/$EXE"
APP="$OUTPUT/$NAME.app"
ICON_SOURCE="icons/Icon.png"

[ -x "$GAME" ] || { echo "No game executable at $GAME; build the game first." >&2; exit 1; }
[ -d "$BUILD/lib/SDL2.framework" ] || { echo "No SDL2.framework in $BUILD/lib." >&2; exit 1; }
[ -d "$BUILD/assets" ] || { echo "No assets folder in $BUILD." >&2; exit 1; }
[ -f "$BUILD/gamecontrollerdb.txt" ] || { echo "No gamecontrollerdb.txt in $BUILD." >&2; exit 1; }

echo "Creating $APP"
mkdir -p "$OUTPUT"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS/lib" "$APP/Contents/Resources"
cp "$GAME" "$APP/Contents/MacOS/$EXE"
ditto "$BUILD/lib/SDL2.framework" "$APP/Contents/MacOS/lib/SDL2.framework"
ditto "$BUILD/assets" "$APP/Contents/Resources/assets"
cp "$BUILD/gamecontrollerdb.txt" "$APP/Contents/Resources/gamecontrollerdb.txt"

# The launcher only sends the output to a log file. Finder starts apps with "/" as the working
# directory; the data folder is a safer place for anything that writes relative to it.
cat > "$APP/Contents/MacOS/$LAUNCHER" <<LAUNCHER_SCRIPT
#!/bin/bash
DATA="\$HOME/Library/Application Support/$EXE"
LOGS="\$HOME/Library/Logs/$EXE"
mkdir -p "\$DATA" "\$LOGS"
HERE="\$(cd "\$(dirname "\$0")" && pwd)"
cd "\$DATA"
exec "\$HERE/$EXE" "\$@" >"\$LOGS/game.log" 2>&1
LAUNCHER_SCRIPT
chmod +x "$APP/Contents/MacOS/$LAUNCHER"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>$NAME</string>
    <key>CFBundleDisplayName</key><string>$NAME</string>
    <key>CFBundleIdentifier</key><string>local.beetle-adventure-racing-recomp</string>
    <key>CFBundleExecutable</key><string>$LAUNCHER</string>
    <key>CFBundleIconFile</key><string>$LAUNCHER</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>11.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.racing-games</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

if [ -f "$ICON_SOURCE" ]; then
    TMP="$(mktemp -d)"
    ICONSET="$TMP/$LAUNCHER.iconset"
    mkdir -p "$ICONSET"
    for size in 16 32 128 256 512; do
        sips -z $size $size "$ICON_SOURCE" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
        double=$((size * 2))
        sips -z $double $double "$ICON_SOURCE" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
    done
    iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/$LAUNCHER.icns"
    rm -rf "$TMP"
else
    echo "Note: no $ICON_SOURCE; the app gets the default icon."
fi

# Sign locally (ad hoc) so macOS treats the bundle as one consistent app.
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || echo "Note: ad hoc signing failed; the app should still run."

if [ "$INSTALL" = 1 ]; then
    rm -rf "/Applications/$NAME.app"
    ditto "$APP" "/Applications/$NAME.app"
    echo "Installed /Applications/$NAME.app"
fi
echo "Done. Settings and saves: ~/Library/Application Support/$EXE"
echo "Log: ~/Library/Logs/$EXE/game.log"
