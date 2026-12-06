#!/bin/bash
# Claudeランチャー: ターミナル用の起動ファイルを作って Terminal で開く
ZIP="$1"
RES="$(cd "$(dirname "$0")" && pwd)"
LDIR="$HOME/BuildWork/.launcher"
mkdir -p "$LDIR" || exit 1
find "$LDIR" -name 'build_*.command' -mtime +7 -delete 2>/dev/null
# バンドルが移動されても動くよう、本体スクリプトを作業場へコピーして使う
cp -f "$RES/run_build.sh" "$RES/upload_github.sh" "$LDIR/" && chmod +x "$LDIR/run_build.sh" "$LDIR/upload_github.sh"
CMD="$LDIR/build_$(date +%Y%m%d-%H%M%S)_$$.command"
{
  echo '#!/bin/bash'
  printf 'exec /bin/bash %q %q\n' "$LDIR/run_build.sh" "$ZIP"
} > "$CMD"
chmod +x "$CMD"
open -a Terminal "$CMD"
