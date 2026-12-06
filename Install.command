#!/bin/bash
# Claudeランチャー by Urushihara v1.5 — デスクトップに置くインストーラー
# 同梱の Claudeランチャー.app の部品から、アイコンに zip を重ねられる形のアプリを
# この Mac の上で組み立ててデスクトップに置きます。
DIR="$(cd "$(dirname "$0")" && pwd)"
SRC="$DIR/Claudeランチャー.app"
RES="$SRC/Contents/Resources"
DEST="$HOME/Desktop/Claudeランチャー.app"
VER="1.5"
pause_exit() { echo; read -n 1 -s -r -p "何かキーを押すと閉じます"; echo; exit "${1:-0}"; }

echo "==== Claudeランチャー by Urushihara v$VER インストール ===="
if [ ! -f "$RES/droplet.applescript" ]; then
  echo "✖ Claudeランチャー.app が見つかりません。Install.command と同じフォルダに置いてください。"
  pause_exit 1
fi

TMP="$(mktemp -d /tmp/claude-launcher.XXXXXX)" || pause_exit 1
APP="$TMP/Claudeランチャー.app"

echo "▶ アプリを組み立てています…"
if /usr/bin/osacompile -o "$APP" "$RES/droplet.applescript"; then
  cp -f "$RES/ui.js" "$RES/launch.sh" "$RES/run_build.sh" "$RES/upload_github.sh" "$RES/AppIcon.icns" "$APP/Contents/Resources/"
  cp -f "$RES/AppIcon.icns" "$APP/Contents/Resources/applet.icns"
  rm -f "$APP/Contents/Resources/Assets.car"
  P="$APP/Contents/Info.plist"
  plutil -replace CFBundleIdentifier -string "jp.urushihara.claudelauncher" "$P"
  plutil -replace CFBundleShortVersionString -string "$VER" "$P"
  plutil -replace CFBundleVersion -string "$VER" "$P"
  plutil -replace CFBundleIconFile -string "applet" "$P"
  plutil -remove CFBundleIconName "$P" 2>/dev/null
  plutil -replace CFBundleGetInfoString -string "Claudeランチャー by Urushihara v$VER" "$P"
  plutil -replace NSHumanReadableCopyright -string "Claudeランチャー by Urushihara v$VER" "$P"
  plutil -replace CFBundleDocumentTypes -json '[{"CFBundleTypeName":"ZIP アーカイブ","CFBundleTypeRole":"Viewer","LSHandlerRank":"Alternate","LSItemContentTypes":["public.zip-archive"]}]' "$P"
  chmod +x "$APP/Contents/Resources/"*.sh
  xattr -cr "$APP" 2>/dev/null
  /usr/bin/codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || echo "（署名の付け直しは省略しました）"
  MODE="アイコンへのドロップ対応"
else
  echo "▲ アイコンへのドロップ対応版を作れなかったため、画面だけの版を置きます。"
  ditto "$SRC" "$APP" || { echo "✖ コピーに失敗しました。"; pause_exit 1; }
  xattr -cr "$APP" 2>/dev/null
  chmod +x "$APP/Contents/MacOS/ClaudeLauncher" "$APP/Contents/Resources/"*.sh
  MODE="画面だけ"
fi

if [ -d "$DEST" ]; then
  echo "▶ 古い Claudeランチャー.app をゴミ箱へ移して置き換えます。"
  mv "$DEST" "$HOME/.Trash/Claudeランチャー_$(date +%Y%m%d-%H%M%S).app" || pause_exit 1
fi
mv "$APP" "$DEST" || { echo "✖ デスクトップに置けませんでした。"; pause_exit 1; }
rmdir "$TMP" 2>/dev/null
touch "$DEST"
mkdir -p "$HOME/BuildWork"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST" >/dev/null 2>&1
echo "✔ デスクトップに Claudeランチャー.app（v$VER・$MODE）を置きました。"
echo "  ・アイコンに zip を重ねる → そのまま組み立て開始"
echo "  ・アイコンをダブルクリック → 画面を開いて zip を落とす"
echo "  作業用フォルダ: $HOME/BuildWork"
open -R "$DEST"
pause_exit 0
