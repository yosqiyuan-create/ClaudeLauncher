#!/bin/bash
# Claudeランチャー by Urushihara v1.5 — ソースの zip 作成と GitHub への自動アップロード（AI は使いません）
#
#   upload_github.sh zip    <ソースの階層> <出力 zip>          … ソース zip を作る
#   upload_github.sh upload <ソースの階層> <リポジトリ名> [--keep-app]
#                                                            … GitHub へ追加・上書きで上げる
#
# ・認証トークンは macOS のキーチェーン（項目名 ClaudeLauncher-GitHub）にだけ保存します。
#   このスクリプトやリポジトリ内のファイルには書きません。
# ・コミットの名前とメールは git の設定（git config --global user.name / user.email）を使います。
#   未設定なら最初の1回だけ聞いて、git の設定に保存します。
# ・リポジトリ側のファイルは消しません（追加と上書きだけ。GitUp と同じ）。

NEW_REPO_PRIVATE=true            # 新しく作るリポジトリを非公開にするか（false で公開）
KC_SERVICE="ClaudeLauncher-GitHub"
API="${CL_API:-https://api.github.com}"
GITBASE="${CL_GIT_BASE:-https://github.com}"

RED=$'\033[1;31m'; GRN=$'\033[1;32m'; RST=$'\033[0m'
say()  { echo "$*"; }
err()  { echo "${RED}✖ $*${RST}"; }

# ---------- ソース zip ----------
make_zip() { # SRCDIR OUT [keep_app]
  local SRCDIR="$1" OUT="$2" KEEP="$3"
  local EX=( 'build/*' '*/build/*' 'dist/*' '*/dist/*' '__pycache__/*' '*/__pycache__/*'
             '.git/*' '*/.git/*' '.git' '*/.git' '.venv/*' '*/.venv/*' '.build/*' '*/.build/*'
             '.pytest_cache/*' '*/.pytest_cache/*' '*.zip' '*.log' '.DS_Store' '*/.DS_Store' )
  [ "$KEEP" = "1" ] || EX+=( '*.app/*' )
  rm -f "$OUT"
  ( cd "$SRCDIR" && zip -r -q -y "$OUT" . -x "${EX[@]}" ) && [ -s "$OUT" ]
}

# ---------- GitHub API ----------
api() { # METHOD PATH [JSON]  → API_CODE / API_BODY
  local args=()
  [ -n "$3" ] && args=( -d "$3" )
  local out
  out="$(printf 'Authorization: Bearer %s\n' "$TOKEN" | curl -sS -X "$1" -H @- \
          -H 'Accept: application/vnd.github+json' -H 'X-GitHub-Api-Version: 2022-11-28' \
          "${args[@]}" -w '\n__HTTP__%{http_code}' "$API$2" 2>&1)"
  API_CODE="${out##*__HTTP__}"
  API_BODY="${out%__HTTP__*}"
}

kc_get()    { security find-generic-password -s "$KC_SERVICE" -w 2>/dev/null; }
kc_delete() { security delete-generic-password -s "$KC_SERVICE" >/dev/null 2>&1; }
kc_save()   { printf 'add-generic-password -U -a %s -s %s -w %s\n' "$1" "$KC_SERVICE" "$TOKEN" | security -i >/dev/null 2>&1; }

check_token() { # → LOGIN
  api GET /user
  [ "$API_CODE" = "200" ] || return 1
  LOGIN="$(printf '%s' "$API_BODY" | sed -n 's/^ *"login": *"\([^"]*\)".*/\1/p' | head -n1)"
  [ -n "$LOGIN" ]
}

get_token() {
  TOKEN="$(kc_get)"
  if [ -n "$TOKEN" ]; then
    check_token && return 0
    say "キーチェーンの GitHub トークンが使えなくなっていました（期限切れなど）。"
    kc_delete
  fi
  if [ ! -t 0 ]; then err "GitHub のトークンがキーチェーンにありません。"; return 1; fi
  echo
  say "GitHub へ自動で上げるには、最初の1回だけトークンが必要です。"
  say "  1) 開いたページ（GitHub のトークン作成画面）で、一番下の「Generate token」を押す"
  say "     （Expiration を「No expiration」にすると、次回から聞かれません）"
  say "  2) 出来た ghp_ で始まる文字列をコピーする"
  say "  3) ここに貼り付けて Enter（画面には表示されません）"
  say "  ※ 空のまま Enter を押すと、今回は上げずに zip を作ります。"
  open "https://github.com/settings/tokens/new?scopes=repo&description=ClaudeLauncher" >/dev/null 2>&1
  printf 'トークン: '
  read -r -s TOKEN; echo
  TOKEN="$(printf '%s' "$TOKEN" | tr -d '[:space:]')"
  [ -n "$TOKEN" ] || { err "トークンが入力されませんでした。"; return 1; }
  check_token || { err "このトークンでは GitHub に接続できませんでした（HTTP $API_CODE）。"; TOKEN=""; return 1; }
  if kc_save "$LOGIN"; then say "${GRN}✔ トークンをキーチェーンに保存しました。次回からは聞かれません。${RST}"
  else say "（キーチェーンへの保存に失敗しました。次回もう一度聞かれます）"; fi
}

# コミットの名前・メール（git の設定。未設定なら1回だけ聞いて保存）
ensure_identity() {
  GIT_NAME="$(git config --global user.name)"
  GIT_EMAIL="$(git config --global user.email)"
  if [ -z "$GIT_NAME" ]; then
    GIT_NAME="$LOGIN"; git config --global user.name "$GIT_NAME"
  fi
  if [ -z "$GIT_EMAIL" ]; then
    [ -t 0 ] || { err "git のメールアドレスが設定されていません。"; return 1; }
    printf 'コミットに使うメールアドレスを入力して Enter（最初の1回だけ）: '
    read -r GIT_EMAIL
    [ -n "$GIT_EMAIL" ] || { err "メールアドレスが入力されませんでした。"; return 1; }
    git config --global user.email "$GIT_EMAIL"
  fi
}

git_t() { # git with the token supplied only through the environment
  GIT_TERMINAL_PROMPT=0 CL_TOKEN="$TOKEN" git -c credential.helper= \
    -c 'credential.helper=!f() { test "$1" = get && printf "username=x-access-token\npassword=%s\n" "$CL_TOKEN"; }; f' "$@"
}

upload() { # SRCDIR REPO [--keep-app]
  local SRCDIR="$1" REPO="$2" KEEP=""
  [ "$3" = "--keep-app" ] && KEEP=1
  REPO="$(printf '%s' "$REPO" | sed -E 's/[^A-Za-z0-9._-]+/-/g; s/^-+//; s/-+$//')"
  [ -n "$REPO" ] || { err "リポジトリ名が決められませんでした。"; return 1; }
  git --version >/dev/null 2>&1 || { err "git が使えません（Xcode のコマンドラインツールが必要です）。"; return 1; }
  command -v zip >/dev/null && command -v unzip >/dev/null && command -v curl >/dev/null || { err "zip / unzip / curl が見つかりません。"; return 1; }

  get_token || return 1
  ensure_identity || return 1
  local OWNER="$LOGIN" URL
  URL="$GITBASE/$OWNER/$REPO"
  say "▶ GitHub へ上げます: $URL"

  api GET "/repos/$OWNER/$REPO"
  if [ "$API_CODE" = "404" ]; then
    say "▶ リポジトリが無いので新しく作ります（非公開: $NEW_REPO_PRIVATE）"
    api POST /user/repos "{\"name\":\"$REPO\",\"private\":$NEW_REPO_PRIVATE,\"auto_init\":true}"
    [ "$API_CODE" = "201" ] || { err "リポジトリを作れませんでした（HTTP $API_CODE）。"; printf '%s\n' "$API_BODY" | head -n 5; return 1; }
    sleep 2
  elif [ "$API_CODE" != "200" ]; then
    err "リポジトリを確認できませんでした（HTTP $API_CODE）。"; return 1
  fi

  local T; T="$(mktemp -d "${TMPDIR:-/tmp}/cl-upload.XXXXXX")" || return 1
  local RC
  (
    set -e
    git_t clone -q --depth 1 "$URL.git" "$T/repo"
    cd "$T/repo"
    if ! git rev-parse -q --verify HEAD >/dev/null; then git checkout -q -b main; fi
    make_zip "$SRCDIR" "$T/src.zip" "$KEEP"
    unzip -o -q "$T/src.zip" -d "$T/repo"     # 追加と上書きだけ（消さない）
    git add -A
    if git diff --cached --quiet; then
      echo "（GitHub 側と同じ内容だったので、変更はありませんでした）"
    else
      git -c user.name="$GIT_NAME" -c user.email="$GIT_EMAIL" commit -q -m "Claudeランチャーから自動アップロード ($(date '+%Y-%m-%d %H:%M'))"
      git_t push -q origin "HEAD:$(git rev-parse --abbrev-ref HEAD)"
    fi
  )
  RC=$?
  rm -rf "$T"
  if [ $RC -eq 0 ]; then
    say "${GRN}✔ GitHub へ上げました: $URL${RST}"
  else
    err "GitHub への送信に失敗しました。"
  fi
  return $RC
}

case "$1" in
  zip)    make_zip "$2" "$3" "$4" ;;
  upload) upload "$2" "$3" "$4"; R=$?; TOKEN=""; exit $R ;;
  *) echo "使い方: $0 zip <SRCDIR> <OUT> | upload <SRCDIR> <REPO> [--keep-app]"; exit 2 ;;
esac
