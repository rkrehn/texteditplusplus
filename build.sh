#!/bin/bash
# Builds TextEdit++.app from source.
#   ./build.sh            -> build/TextEdit++.app
#   ./build.sh --install  -> installs to /Applications (or ~/Applications) and removes old TabPad copies
set -euo pipefail
cd "$(dirname "$0")"

NAME="TextEdit++"
EXE="TextEditPlusPlus"
APP="build/$NAME.app"
ARCH="$(uname -m)"
LSREG="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

if ! command -v swiftc >/dev/null 2>&1; then
    echo "swiftc not found. Install Apple's command line tools first:"
    echo "    xcode-select --install"
    exit 1
fi

# Quit running copies (TextEdit++ and the old TabPad) normally, so they save their tabs first.
quit_app() {   # $1 = process name, $2 = bundle id
    if pgrep -x "$1" >/dev/null 2>&1; then
        echo "Quitting running $1 (your tabs are saved)…"
        osascript -e "tell application id \"$2\" to quit" >/dev/null 2>&1 || true
        for _ in $(seq 1 20); do pgrep -x "$1" >/dev/null 2>&1 || break; sleep 0.5; done
    fi
}
quit_app "$EXE" "local.texteditplusplus.editor"
quit_app "TabPad" "local.tabpad.editor"

rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "Compiling $NAME ($ARCH)…"
swiftc -O -swift-version 5 \
    -target "${ARCH}-apple-macos12.0" \
    -framework AppKit \
    Sources/*.swift \
    -o "$APP/Contents/MacOS/$EXE"

cp Info.plist "$APP/Contents/Info.plist"

echo "Building icon…"
ICONSET="build/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
    sips -z $s $s Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
    d=$((s * 2))
    sips -z $d $d Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns" || echo "  (icon skipped)"

# Ad-hoc sign so macOS is happy running a locally built app.
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true

DEST="$APP"
if [[ "${1:-}" == "--install" ]]; then
    TARGET_DIR="/Applications"
    [[ -w "$TARGET_DIR" ]] || { TARGET_DIR="$HOME/Applications"; mkdir -p "$TARGET_DIR"; }
    rm -rf "$TARGET_DIR/$NAME.app"
    cp -R "$APP" "$TARGET_DIR/"
    DEST="$TARGET_DIR/$NAME.app"

    # Remove the old TabPad app so Finder only offers TextEdit++.
    for old in "/Applications/TabPad.app" "$HOME/Applications/TabPad.app"; do
        if [[ -d "$old" ]]; then
            [[ -x "$LSREG" ]] && "$LSREG" -u "$old" >/dev/null 2>&1 || true
            rm -rf "$old"
            echo "Removed old $old"
        fi
    done
    # Remove the build copy so Finder only knows one TextEdit++ (two copies can launch two instances).
    [[ -x "$LSREG" ]] && "$LSREG" -u "$PWD/$APP" >/dev/null 2>&1 || true
    rm -rf "$APP"
fi

# Register with Launch Services so "Open With → TextEdit++" shows up in Finder.
[[ -x "$LSREG" ]] && "$LSREG" -f "$DEST" >/dev/null 2>&1 || true

echo ""
echo "Done: $DEST"
echo "Run it with:  open \"$DEST\""
