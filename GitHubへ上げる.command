#!/bin/bash
# Claudeランチャー by Urushihara v1.5 — このフォルダ（ランチャー自身）を GitHub の ClaudeLauncher リポジトリへ上げる
# 組み立て後の自動アップロードと同じ仕組み（upload_github.sh）を使います。追加と上書きだけで、消しません。
DIR="$(cd "$(dirname "$0")" && pwd)"
TOOLS="$DIR/Claudeランチャー.app/Contents/Resources/upload_github.sh"
echo "==== Claudeランチャー by Urushihara v1.5 — ClaudeLauncher リポジトリへ上げる ===="
if /bin/bash "$TOOLS" upload "$DIR" ClaudeLauncher --keep-app; then
  echo "完了しました。"
else
  echo "上げられませんでした。上の表示を確認してください（今まで通り GitUp でも上げられます）。"
fi
echo
read -n 1 -s -r -p "何かキーを押すと閉じます"; echo
