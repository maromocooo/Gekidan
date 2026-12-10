#!/usr/bin/env bash
# 先行調査 kantoku-agent-prompt-input の 1 回分を回す。本物の claude を呼ぶ。
#   run.sh p1 [<tag>]   200000 バイトを超える頼みを標準入力で渡す
#   run.sh p2 [<tag>]   同じ形の頼みを .kantoku/prompts/<回>/ に 32768 バイト以下で分けて置き、短い文だけを引数に載せる
# 旗は Kantoku の修正ループの開発役と同じ: claude -p --permission-mode acceptEdits --allowedTools Bash
#   （--output-format stream-json --verbose も同じ。記録を取るのに使う）
# 結果は $BASE/runs/<case><-tag>-<時刻>/。試し用のプロジェクトは $BASE/<case><-tag>/（毎回作り直す）。
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
BASE="${KAPI_BASE:-$HOME/Gekidan/.tmp/kapi}"
export PATH="$HOME/Gekidan/.tools/bin:$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
case_="$1"; tag="${2:-}"
name="$case_${tag:+-$tag}"
STAMP="$(date +%Y%m%d-%H%M%S)"
RUN="$BASE/runs/$name-$STAMP"
mkdir -p "$RUN"
PROJ="$BASE/$name"
RUNDIR_NAME="kapi-$name-$STAMP"   # .kantoku/prompts/<回>/ の <回>
PDIR="$PROJ/.kantoku/prompts/$RUNDIR_NAME"
FLAGS=(-p --permission-mode acceptEdits --allowedTools Bash --output-format stream-json --verbose)

bash "$HERE/make-fixture.sh" "$name" >/dev/null

argsizes() { # 渡す引数 1 つずつのバイト数（長い引数は先頭 60 文字だけ。ホームは $HOME に）
  local i=0
  for a in "$@"; do
    printf '%d\t%d\t%s\n' "$i" "$(printf '%s' "$a" | wc -c | tr -d ' ')" \
      "$(printf '%s' "$a" | head -c 60 | LC_ALL=C tr '\n' ' ' | sed "s#$HOME#\$HOME#g")"
    i=$((i+1))
  done > "$RUN/argsizes.tsv"
  awk -F'\t' 'BEGIN{m=0}{if($2>m)m=$2}END{print "max_arg_bytes=" m; print "all_le_16384=" (m<=16384?"yes":"no")}' \
    "$RUN/argsizes.tsv" > "$RUN/argsizes-summary.txt"
}

case "$case_" in
  p1)
    python3 -I "$HERE/prep.py" stdin "$RUN" > /dev/null || { echo "prep failed" >&2; exit 1; }
    echo "stdin_bytes=$(wc -c < "$RUN/prompt.txt" | tr -d ' ')" > "$RUN/stdin-bytes.txt"
    argsizes claude "${FLAGS[@]}"
    (cd "$PROJ" && claude "${FLAGS[@]}" < "$RUN/prompt.txt" > "$RUN/out" 2> "$RUN/stderr.txt"; echo "exit=$?" > "$RUN/exit.txt")
    rm -f "$RUN/prompt.txt"   # 決まった形の行だけなので残す必要はない（印の値は markers.json にある）
    ;;
  p2)
    python3 -I "$HERE/prep.py" split "$RUN" "$PROJ" "$RUNDIR_NAME" > /dev/null || { echo "prep failed" >&2; exit 1; }
    K="$(cat "$RUN/arg-kickoff.txt")"
    argsizes claude "${FLAGS[@]}" "$K"
    (cd "$PROJ" && git status --short) > "$RUN/git-status-while-placed.txt"
    (cd "$PROJ" && claude "${FLAGS[@]}" "$K" < /dev/null > "$RUN/out" 2> "$RUN/stderr.txt"; echo "exit=$?" > "$RUN/exit.txt")
    ;;
  *) echo "unknown case: $case_" >&2; exit 2 ;;
esac

if [ -s "$RUN/out" ] && head -c 1 "$RUN/out" | grep -q '{'; then
  python3 -I "$HERE/analyze.py" "$RUN/out" "$RUN/markers.json" > "$RUN/analysis.json"
  python3 -I -c 'import json,sys
for raw in open(sys.argv[1]):
    try: ev=json.loads(raw)
    except Exception: continue
    if ev.get("type")=="result": open(sys.argv[2],"w").write(ev.get("result") or "")' "$RUN/out" "$RUN/answer.txt"
fi
# 置いたファイルとフォルダを消し、.kantoku/ の下が git status に出ないことを残す
(cd "$PROJ" && git status --short) > "$RUN/git-status-before-cleanup.txt"
rm -rf "$PDIR"
rmdir "$PROJ/.kantoku/prompts" "$PROJ/.kantoku" 2>/dev/null
(cd "$PROJ" && git status --short) > "$RUN/git-status-after-cleanup.txt"
(cd "$PROJ" && { find .kantoku 2>/dev/null || true; }) > "$RUN/kantoku-dir-after-cleanup.txt"
claude --version > "$RUN/claude-version.txt" 2>&1
{ sw_vers; uname -sr; } > "$RUN/os.txt" 2>&1
for f in "$RUN"/out "$RUN"/stderr.txt "$RUN"/markers.json "$RUN"/arg-kickoff.txt "$RUN"/answer.txt; do
  [ -f "$f" ] && sed -i '' "s#$HOME#\$HOME#g" "$f"
done
echo "$RUN"
