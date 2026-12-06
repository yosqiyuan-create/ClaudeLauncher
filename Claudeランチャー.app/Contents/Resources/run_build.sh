#!/bin/bash
# Claudeランチャー by Urushihara v1.5 — ターミナル内で動く組み立て開始スクリプト
# 失敗してもこのウィンドウは閉じません（最後に普通のシェルを残します）。

ZIP="$1"
BASE="$HOME/BuildWork"
PROMPT='このフォルダのアプリを組み立ててください。リポジトリの中の組み立てスクリプト（build_mac.sh 等）を使い、完成した .app を作り、デスクトップに置いてください。.app の zip は作らないでください（組み立てスクリプトが zip を作る場合も、デスクトップには置かないでください）。途中でテストや部品の不足で止まったら、原因を調べて、ソースの意味を変えない範囲で直してから続けてください。終わったら、出来た .app の場所を報告してください。'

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

# 組み立て成功後に GitHub アップロード用のソース zip を作る（Claude は使わない）
make_src_zip() {
  local TOOLS; TOOLS="$(cd "$(dirname "$0")" && pwd)/upload_github.sh"
  # README.md がある一番浅い階層（build / dist / .git などの中は見ない）
  local SRCDIR="" RM
  RM="$(cd "$WORK" && find . \( -name build -o -name dist -o -name .git -o -name __pycache__ -o -name node_modules -o -name .venv -o -name .build -o -name .pytest_cache -o -name '*.app' \) -prune -o -type f -iname 'README.md' -print 2>/dev/null \
        | awk -F/ '{print NF "\t" $0}' | sort -n | head -n1 | cut -f2-)"
  if [ -n "$RM" ]; then SRCDIR="$WORK/$(dirname "$RM")"; else SRCDIR="$WORK"; fi
  SRCDIR="$(cd "$SRCDIR" && pwd)"
  # アプリ名 = 元 zip 名のアプリ名部分（末尾の -src や版番号を取る）。リポジトリ名と zip 名に使う
  local APP
  APP="$(printf '%s' "$NAME" | sed -E 's/[-_ ][sS][rR][cC]$//; s/[-_ ][vV]?[0-9]+(\.[0-9]+)*$//')"
  [ -n "$APP" ] || APP="$NAME"

  # 1) GitHub へ自動アップロード（成功したら zip は作らない）
  echo
  echo "▶ ソースを GitHub へ自動で上げます（元の階層: $SRCDIR）"
  if /bin/bash "$TOOLS" upload "$SRCDIR" "$APP"; then
    return
  fi

  # 2) 失敗した時だけ、今まで通りデスクトップに <アプリ名>.zip を作る
  echo
  echo "▶ 代わりにアップロード用のソース zip を作っています…"
  local DESK="$HOME/Desktop"; mkdir -p "$DESK"
  local OUT="$DESK/${APP}.zip" TMPZ="$BASE/.launcher/src_$$.zip"
  if ! command -v zip >/dev/null 2>&1; then
    echo "${RED}✖ zip コマンドが見つからないため、ソース zip は作れませんでした。${RST}"; return
  fi
  if ! /bin/bash "$TOOLS" zip "$SRCDIR" "$TMPZ"; then
    echo "${RED}✖ ソース zip を作れませんでした（上の表示を確認してください）。${RST}"; rm -f "$TMPZ"; return
  fi
  mv -f "$TMPZ" "$OUT" || { echo "${RED}✖ ソース zip をデスクトップに置けませんでした。${RST}"; return; }
  local TOTAL ZSIZE
  TOTAL="$(unzip -l "$OUT" 2>/dev/null | tail -n1 | awk '{print $1}')"
  ZSIZE="$(wc -c < "$OUT" | tr -d ' ')"
  human() { awk -v b="$1" 'BEGIN{ if(b>=1048576) printf "%.1f MB", b/1048576; else if(b>=1024) printf "%.1f KB", b/1024; else printf "%d バイト", b }'; }
  echo "${GRN}✔ ソース zip を作りました。${RST}"
  echo "  場所        : $OUT"
  echo "  中身の合計  : $(human "${TOTAL:-0}")（zip の大きさ $(human "$ZSIZE")）"
  echo
  echo "${RED}★ アップロード出来ませんでした。この zip を GitUp に入れてください。${RST}"
}

printf '\033]0;Claudeランチャー\007'
echo "${BLU}==== Claudeランチャー by Urushihara v1.5 ====${RST}"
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
  make_src_zip
else
  echo "${RED}✖ Claude Code がエラーで終了しました（終了コード $RC）。上の表示を確認してください。${RST}"
fi
stay_open
