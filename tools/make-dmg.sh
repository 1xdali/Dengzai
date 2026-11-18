#!/bin/zsh
# Build a styled drag-to-Applications DMG for 灯仔.
# Internal step: wrap an existing signed App in a DMG.
set -eu
ROOT="${0:A:h:h}"
cd "$ROOT"

if [[ $# -ne 2 ]]; then
  echo "用法：zsh tools/make-dmg.sh path/to/灯仔.app --with-plugins | --without-plugins" >&2
  exit 2
fi
APP="$1"
RESOURCES="$APP/Contents/Resources"
case "$2" in
  --with-plugins)
    LABEL="全插件版"
    [[ -s "$RESOURCES/PluginCatalog.json" && -d "$RESOURCES/Plugins" ]] || {
      echo "全插件版缺少插件清单或插件目录：$APP" >&2; exit 1
    }
    ;;
  --without-plugins)
    LABEL="基础版"
    [[ ! -e "$RESOURCES/PluginCatalog.json" && ! -e "$RESOURCES/Plugins" ]] || {
      echo "基础版仍包含插件资源：$APP" >&2; exit 1
    }
    ;;
  *) echo "未知包型：$2" >&2; exit 2 ;;
esac
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
VOL="灯仔 ${VERSION} ${LABEL}"
DMG_NAME="灯仔-${VERSION}-${LABEL}.dmg"
OUT_DIR="${DENGZAI_DMG_OUTPUT_DIR:-$ROOT/dist/releases}"
STAGE="$ROOT/.build/dmg-stage"
RW_DMG="$ROOT/.build/灯仔-rw.dmg"
FINAL_DMG="$OUT_DIR/$DMG_NAME"
BG_SRC="$ROOT/Resources/dmg/background-source.jpg"
BG_PNG="$ROOT/Resources/dmg/background.png"

# Content size in Finder points; background is 2× pixels @ 144 DPI.
WIN_W=640
WIN_H=360
TITLEBAR_H=28
ICON_SIZE=128
# Must match circle centers composited into Resources/dmg/background-source.jpg
ICON_APP_X=190
ICON_APP_Y=172
ICON_APPS_X=440
ICON_APPS_Y=172

[[ -d "$APP" ]] || { echo "missing app: $APP" >&2; exit 1; }
[[ -f "$BG_SRC" ]] || { echo "missing background: $BG_SRC" >&2; exit 1; }

mkdir -p "$OUT_DIR" "$ROOT/.build" "$ROOT/Resources/dmg"
sips -s format png -z $((WIN_H * 2)) $((WIN_W * 2)) "$BG_SRC" --out "$BG_PNG" >/dev/null
sips -s dpiWidth 144 -s dpiHeight 144 "$BG_PNG" >/dev/null

rm -rf "$STAGE"
mkdir -p "$STAGE/.background"
ditto "$APP" "$STAGE/灯仔.app"
ln -s /Applications "$STAGE/Applications"
ditto "$BG_PNG" "$STAGE/.background/background.png"

MOUNT_POINT="/Volumes/${VOL}"
if [[ -d "$MOUNT_POINT" ]]; then
  hdiutil detach "$MOUNT_POINT" -force >/dev/null 2>&1 || true
fi
rm -f "$RW_DMG" "$FINAL_DMG"

SIZE_MB=$(( $(du -sm "$STAGE" | awk '{print $1}') + 24 ))
hdiutil create -srcfolder "$STAGE" -volname "$VOL" -fs HFS+ \
  -format UDRW -size "${SIZE_MB}m" "$RW_DMG" >/dev/null

DEVICE="$(hdiutil attach -readwrite -noverify -noautoopen "$RW_DMG" | awk 'END{print $1}')"
for i in {1..80}; do
  [[ -d "$MOUNT_POINT" ]] && break
  sleep 0.1
done
[[ -d "$MOUNT_POINT" ]] || { echo "mount failed: $MOUNT_POINT" >&2; exit 1; }

mkdir -p "$MOUNT_POINT/.background"
ditto "$BG_PNG" "$MOUNT_POINT/.background/background.png"
if command -v SetFile >/dev/null 2>&1; then
  SetFile -a V "$MOUNT_POINT/.background" || true
fi

RIGHT=$((200 + WIN_W))
BOTTOM=$((120 + WIN_H + TITLEBAR_H))

osascript <<APPLESCRIPT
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
    set background picture of opts to file ".background:background.png"
    set position of item "灯仔.app" to {$ICON_APP_X, $ICON_APP_Y}
    set position of item "Applications" to {$ICON_APPS_X, $ICON_APPS_Y}
    close
    open
    delay 0.6
    set bounds of container window to {200, 120, $RIGHT, $BOTTOM}
    set opts to icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to $ICON_SIZE
    set background picture of opts to file ".background:background.png"
    set position of item "灯仔.app" to {$ICON_APP_X, $ICON_APP_Y}
    set position of item "Applications" to {$ICON_APPS_X, $ICON_APPS_Y}
    update without registering applications
    delay 1.2
    close
  end tell
end tell
APPLESCRIPT

sync
sleep 1.5
[[ -f "$MOUNT_POINT/.DS_Store" ]] || echo "warning: no .DS_Store yet" >&2

hdiutil detach "$DEVICE" -force >/dev/null
sleep 0.5
hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$FINAL_DMG" >/dev/null
rm -f "$RW_DMG"
rm -rf "$STAGE"

IDENTITY="${DENGZAI_SIGNING_IDENTITY:-}"
if [[ -z "$IDENTITY" ]]; then
  IDENTITY="$(security find-identity -p codesigning 2>/dev/null | awk '/"Sidebrain Local Signing"/ {print $2; exit}')"
fi
if [[ -n "${IDENTITY:-}" ]]; then
  codesign --force --sign "$IDENTITY" "$FINAL_DMG" 2>/dev/null || true
fi

echo "$FINAL_DMG"
(cd "$OUT_DIR" && shasum -a 256 "$DMG_NAME" > "$DMG_NAME.sha256")
ls -lh "$FINAL_DMG"
