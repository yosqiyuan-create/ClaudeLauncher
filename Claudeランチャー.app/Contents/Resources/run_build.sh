#!/bin/bash
# Claudeランチャー by Urushihara v1.2 — ターミナル内で動く組み立て開始スクリプト
# 失敗してもこのウィンドウは閉じません（最後に普通のシェルを残します）。

ZIP="$1"
BASE="$HOME/BuildWork"
PROMPT='このフォルダのアプリを組み立ててください。リポジトリの中の組み立てスクリプト（build_mac.sh 等）を使い、完成した .app を作り、zip にしてデスクトップに置いてください。途中でテストや部品の不足で止まったら、原因を調べて、ソースの意味を変えない範囲で直してから続けてください。組み立てが成功したら、続けて GitHub アップロード用のソース zip も作ってください。中身はこのアプリのソース一式で、作業フォルダの中の README がある階層（リポジトリの本体の階層）の中身を zip の直下に入れてください（上位のフォルダごと入れない）。build フォルダ、dist フォルダ、__pycache__ フォルダ、.git フォルダ、.app 本体、既にある zip ファイル、ビルドログ（build.log など）は除いてください。名前は「<アプリ名>-<バージョン>-src.zip」（例： cinemavibe-1.5.0-src.zip）とし、バージョンはアプリ本体の版番号から取って、デスクトップに置いてください。このソース zip は完成した .app の zip とは別物で、両方を作ってください。終わったら、出来た .app と zip の場所、ソース zip の場所と中身の合計サイズを報告してください。'

RED=$'\033[1;31m'; GRN=$'\033[1;32m'; BLU=$'\033[1;34m'; RST=$'\033[0m'

stay_open() {
  echo
  echo "${BLU}（このウィンドウは開いたままです。閉じる時は ⌘W で閉じてください）${RST}"
  [ -n "$WORK" ] && [ -d "$WORK" ] && cd "$WORK"
  exec "${SHELL:-/bin/zsh}" -l
}

fail() {
  echo
  echo "${RED}✖ エラー: $*${RST}"
  echo "${RED}  上に表示されている内容がエラーの全文です。${RST}"
  stay_open
}

printf '\033]0;Claudeランチャー\007'
echo "${BLU}==== Claudeランチャー by Urushihara v1.2 ====${RST}"
echo

[ -n "$ZIP" ] || fail "zip ファイルが指定されていません。"
[ -f "$ZIP" ] || fail "zip ファイルが見つかりません: $ZIP"

# アプリ名 = zip のファイル名（「 (1)」や GitHub の「-main」は取る）
NAME="$(basename "$ZIP")"; NAME="${NAME%.*}"
NAME="$(printf '%s' "$NAME" | sed -E 's/ ?\([0-9]+\)$//; s/-(main|master)$//; s#[/:]#_#g; s/^\.+//')"
[ -n "$NAME" ] || NAME="app"
WORK="$BASE/$NAME"

echo "zip        : $ZIP"
echo "作業フォルダ: $WORK"
echo

mkdir -p "$BASE" || fail "作業用フォルダを作れません: $BASE"

# 1) 一時フォルダへ解凍
TMP="$BASE/.launcher/unzip_$$"
rm -rf "$TMP"; mkdir -p "$TMP" || fail "一時フォルダを作れません: $TMP"
echo "▶ 解凍しています…"
if command -v ditto >/dev/null 2>&1; then
  ditto -x -k "$ZIP" "$TMP" || fail "zip の解凍に失敗しました。"
else
  unzip -q "$ZIP" -d "$TMP" || fail "zip の解凍に失敗しました。"
fi
rm -rf "$TMP/__MACOSX" "$TMP/.DS_Store"

# zip の中身が「フォルダ1つだけ」なら、その中身を作業フォルダの直下に置く
SRC="$TMP"
shopt -s nullglob dotglob
ENTRIES=("$TMP"/*)
if [ ${#ENTRIES[@]} -eq 1 ] && [ -d "${ENTRIES[0]}" ] && [[ "${ENTRIES[0]}" != *.app ]]; then
  SRC="${ENTRIES[0]}"
fi
[ -n "$(ls -A "$SRC")" ] || fail "zip の中身が空です。"

# 2) 前回の作業フォルダがあれば _old へ退避（Claude の許可設定 .claude は引き継ぐ）
if [ -e "$WORK" ]; then
  OLD="$BASE/_old/${NAME}_$(date +%Y%m%d-%H%M%S)"
  mkdir -p "$BASE/_old" || fail "退避用フォルダを作れません。"
  mv "$WORK" "$OLD" || fail "前回の作業フォルダを退避できません: $WORK"
  echo "▶ 前回の作業フォルダを退避しました: $OLD"
fi
mkdir -p "$WORK" || fail "作業フォルダを作れません: $WORK"
mv "$SRC"/* "$WORK"/ || fail "解凍したファイルを作業フォルダへ移せません。"
rm -rf "$TMP"
if [ -n "$OLD" ] && [ -d "$OLD/.claude" ] && [ ! -e "$WORK/.claude" ]; then
  cp -R "$OLD/.claude" "$WORK/.claude"
fi
command -v xattr >/dev/null 2>&1 && xattr -dr com.apple.quarantine "$WORK" 2>/dev/null
shopt -u dotglob
echo "${GRN}✔ 解凍しました。${RST}"
echo

# 3) Claude Code を探す
export PATH="$PATH:$HOME/.local/bin:$HOME/.claude/local:$HOME/.npm-global/bin:/opt/homebrew/bin:/usr/local/bin"
CLAUDE="$(command -v claude 2>/dev/null)"
if [ -z "$CLAUDE" ] && [ -x /bin/zsh ]; then
  ZPATH="$(/bin/zsh -lic 'printf "__P__%s__P__" "$PATH"' 2>/dev/null | sed -n 's/.*__P__\(.*\)__P__.*/\1/p' | tail -n1)"
  [ -n "$ZPATH" ] && export PATH="$ZPATH:$PATH"
  CLAUDE="$(command -v claude 2>/dev/null)"
fi
[ -n "$CLAUDE" ] || fail "Claude Code（claude コマンド）が見つかりません。Claude Code をインストールしてから、もう一度「組み立て開始」を押してください。"

# 4) Claude Code を起動（最初の指示として組み立ての指示文を渡す）
cd "$WORK" || fail "作業フォルダに移動できません: $WORK"
echo "▶ Claude Code を起動します（$CLAUDE）"
echo "  許可を求められた時だけ答えてください。"
echo
"$CLAUDE" "$PROMPT"
RC=$?
echo
if [ $RC -eq 0 ]; then
  echo "${GRN}✔ Claude Code が終了しました。${RST}"
else
  echo "${RED}✖ Claude Code がエラーで終了しました（終了コード $RC）。上の表示を確認してください。${RST}"
fi
stay_open
