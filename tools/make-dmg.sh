#!/bin/zsh
# Build a styled drag-to-Applications DMG for 灯仔.
# Internal step: wrap an existing signed App in a DMG.
set -eu
ROOT="${0:A:h:h}"
cd "$ROOT"

if [[ $# -ne 1 ]]; then
  echo "用法：zsh tools/make-dmg.sh path/to/灯仔.app" >&2
  exit 2
fi
APP="$1"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
VOL="${DENGZAI_DMG_VOLNAME:-灯仔 ${VERSION}}"
DMG_NAME="${DENGZAI_DMG_NAME:-灯仔.dmg}"
OUT_DIR="${DENGZAI_DMG_OUTPUT_DIR:-$ROOT/dist}"
FINAL_DMG="$OUT_DIR/$DMG_NAME"
BG_PNG_SRC="$ROOT/Resources/dmg/background.png"
BG_JPG_SRC="$ROOT/Resources/dmg/background-source.jpg"

# Content size in Finder points; background is 2× pixels @ 144 DPI.
WIN_W=640
WIN_H=360
TITLEBAR_H=28
ICON_SIZE=128
# Must match circle centers composited into Resources/dmg/background.png
ICON_APP_X=190
ICON_APP_Y=172
ICON_APPS_X=440
ICON_APPS_Y=172

[[ -d "$APP" ]] || { echo "missing app: $APP" >&2; exit 1; }
if [[ ! -f "$BG_PNG_SRC" && ! -f "$BG_JPG_SRC" ]]; then
  echo "missing background: $BG_PNG_SRC (or $BG_JPG_SRC)" >&2
  exit 1
fi

mkdir -p "$OUT_DIR" "$ROOT/.build"
STAGE=$(mktemp -d "$ROOT/.build/dmg-stage.XXXXXX")
RW_DMG="$STAGE/writable.dmg"
BG_PNG="$STAGE/background.png"
MOUNT_POINT="/Volumes/${VOL}"
DEVICE=""
cleanup() {
  if [[ -n "$DEVICE" ]]; then
    hdiutil detach "$DEVICE" -force >/dev/null 2>&1 || true
  fi
  rm -rf "$STAGE"
}
trap cleanup EXIT
if [[ -f "$BG_PNG_SRC" ]]; then
  cp "$BG_PNG_SRC" "$BG_PNG"
else
  sips -s format png -z $((WIN_H * 2)) $((WIN_W * 2)) "$BG_JPG_SRC" --out "$BG_PNG" >/dev/null
  sips -s dpiWidth 144 -s dpiHeight 144 "$BG_PNG" >/dev/null
fi

IMAGE="$STAGE/image"
mkdir -p "$IMAGE/.background"
ditto "$APP" "$IMAGE/灯仔.app"
ln -s /Applications "$IMAGE/Applications"
ditto "$BG_PNG" "$IMAGE/.background/background.png"
[[ ! -e "$MOUNT_POINT" ]] || { echo "请先推出已挂载的 $VOL" >&2; exit 1; }

SIZE_MB=$(( $(du -sm "$IMAGE" | awk '{print $1}') + 24 ))
hdiutil create -srcfolder "$IMAGE" -volname "$VOL" -fs HFS+ \
  -format UDRW -size "${SIZE_MB}m" "$RW_DMG" >/dev/null

ATTACH_OUTPUT=$(hdiutil attach -readwrite -noverify -noautoopen "$RW_DMG")
DEVICE="$(print -r -- "$ATTACH_OUTPUT" | awk '/^\/dev\// {print $1; exit}')"
[[ -n "$DEVICE" ]] || { echo "missing disk device: $MOUNT_POINT" >&2; exit 1; }
for i in {1..80}; do
  [[ -d "$MOUNT_POINT" ]] && break
  sleep 0.1
done
[[ -d "$MOUNT_POINT" ]] || { echo "mount failed: $MOUNT_POINT" >&2; exit 1; }

mkdir -p "$MOUNT_POINT/.background"
ditto "$BG_PNG" "$MOUNT_POINT/.background/background.png"

RIGHT=$((200 + WIN_W))
BOTTOM=$((120 + WIN_H + TITLEBAR_H))
BG_POSIX="$MOUNT_POINT/.background/background.png"

if ! osascript <<APPLESCRIPT
tell application "Finder"
  activate
  tell disk "$VOL"
    open
    delay 0.4
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set bounds of container window to {200, 120, $RIGHT, $BOTTOM}
    set opts to icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to $ICON_SIZE
    set background picture of opts to (POSIX file "$BG_POSIX" as alias)
    set position of item "灯仔.app" to {$ICON_APP_X, $ICON_APP_Y}
    set position of item "Applications" to {$ICON_APPS_X, $ICON_APPS_Y}
    close
    open
    delay 0.6
    set bounds of container window to {200, 120, $RIGHT, $BOTTOM}
    set opts to icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to $ICON_SIZE
    set background picture of opts to (POSIX file "$BG_POSIX" as alias)
    set position of item "灯仔.app" to {$ICON_APP_X, $ICON_APP_Y}
    set position of item "Applications" to {$ICON_APPS_X, $ICON_APPS_Y}
    update without registering applications
    delay 1.2
    close
  end tell
end tell
APPLESCRIPT
then
  if [[ "${CI:-}" == "true" ]]; then
    echo "warning: Finder AppleScript failed in CI environment; continuing without custom .DS_Store layout" >&2
  else
    echo "error: Finder AppleScript failed while styling DMG" >&2
    exit 1
  fi
fi

if command -v SetFile >/dev/null 2>&1; then
  SetFile -a V "$MOUNT_POINT/.background" || true
fi

sync
sleep 1.5
[[ -f "$MOUNT_POINT/.DS_Store" ]] || echo "warning: no .DS_Store yet" >&2

hdiutil detach "$DEVICE" -force >/dev/null
DEVICE=""
sleep 0.5
candidate="$STAGE/$DMG_NAME"
hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$candidate" >/dev/null
hdiutil verify "$candidate" >/dev/null
rm -f "$RW_DMG"

IDENTITY="${DENGZAI_SIGNING_IDENTITY:-}"
if [[ -z "$IDENTITY" ]]; then
  IDENTITY="$(security find-identity -p codesigning 2>/dev/null | awk '/"Sidebrain Local Signing"/ {print $2; exit}')"
fi
if [[ -n "${IDENTITY:-}" ]]; then
  codesign --force --sign "$IDENTITY" "$candidate" 2>/dev/null || true
fi

if [[ "${DENGZAI_DMG_SKIP_SHA256:-0}" != "1" ]]; then
  (cd "$STAGE" && shasum -a 256 "$DMG_NAME" > "$DMG_NAME.sha256")
  mv -f "$STAGE/$DMG_NAME.sha256" "$FINAL_DMG.sha256"
fi
mv -f "$candidate" "$FINAL_DMG"
echo "$FINAL_DMG"
ls -lh "$FINAL_DMG"
