#!/usr/bin/env bash
# 先行調査 agent-read-split-prompt の 1 回分を回す。本物の claude を呼ぶ。
#   run.sh <case> [<tag>]
#   case: p1 p2 p3 p4 p5r p5w p6
#   tag:  同じ case を何回も回すときの区別（p5r-1 など）。試し用のプロジェクトと置き場の名前に入る
# 結果は $BASE/runs/<case><-tag>-<時刻>/。試し用のプロジェクトは $BASE/<case><-tag>/（毎回作り直す）。
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
BASE="${ARSP_BASE:-$HOME/Gekidan/.tmp/arsp}"
export PATH="$HOME/Gekidan/.tools/bin:$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
case_="$1"; tag="${2:-}"
name="$case_${tag:+-$tag}"
STAMP="$(date +%Y%m%d-%H%M%S)"
RUN="$BASE/runs/$name-$STAMP"
mkdir -p "$RUN"
PROJ="$BASE/$name"
RUNDIR_NAME="arsp-$name-$STAMP"        # .daihon/sakka/prompts/<回>/ の <回>
PDIR="$PROJ/.daihon/sakka/prompts/$RUNDIR_NAME"

# Sakka 0.2.1 の書く 1 回きりの既定の許し（Sakka/src/agent.rs の WRITE_ALLOWED_TOOLS と同じ）
WRITE_TOOLS="Read Edit Write Glob Grep Bash(daihon status:*) Bash(daihon validate:*) Bash(daihon diff:*) Bash(daihon spec:*) Bash(daihon init:*) Bash(sakka validate:*) Bash(sakka summary:*) Bash(sakka prompt:*) Bash(kantoku spike list:*) Bash(kantoku manual:*) Bash(git status:*) Bash(git diff:*) Bash(git log:*)"
SJ=(--output-format stream-json --verbose)   # 記録を取るためだけ（許しの扱いは変わらない）

prep() { # <ask> <kick>
  bash "$HERE/make-fixture.sh" "$name" >/dev/null
  python3 -I "$HERE/prep.py" "$1" "$2" "$PROJ" "$RUN" "$RUNDIR_NAME" > /dev/null || { echo "prep failed" >&2; exit 1; }
  K="$(cat "$RUN/arg-kickoff.txt")"
}

snap() { # 台本ディレクトリの外のファイル（.git と指示のファイルを除く）の shasum
  (cd "$PROJ" && find . -type f -not -path './.git/*' -not -path './daihon/*' -not -path './.daihon/sakka/prompts/*' -print0 \
     | sort -z | xargs -0 shasum)
}

argsizes() { # 渡す引数 1 つずつのバイト数（長い引数は先頭 60 文字だけ。ホームは $HOME に）
  local i=0
  for a in "$@"; do
    printf '%d\t%d\t%s\n' "$i" "$(printf '%s' "$a" | wc -c | tr -d ' ')" "$(printf '%s' "$a" | head -c 60 | LC_ALL=C tr '\n' ' ' | sed "s#$HOME#\$HOME#g")"
    i=$((i+1))
  done > "$RUN/argsizes.tsv"
}

call() { # claude を呼んで終了コードを残す（標準入力は空）
  argsizes "$@"
  (cd "$PROJ" && "$@" < /dev/null > "$RUN/out" 2> "$RUN/stderr.txt"; echo "exit=$?" > "$RUN/exit.txt")
}

finish() {
  local blocked_opt=()
  [ -n "${BLOCKED:-}" ] && blocked_opt=(--blocked "$BLOCKED")
  if [ -s "$RUN/out" ] && head -c 1 "$RUN/out" | grep -q '{'; then
    python3 -I "$HERE/analyze.py" "$RUN/out" "$RUN/markers.json" ${blocked_opt[@]+"${blocked_opt[@]}"} > "$RUN/analysis.json"
    python3 -I -c 'import json,sys
for raw in open(sys.argv[1]):
    try: ev=json.loads(raw)
    except Exception: continue
    if ev.get("type")=="result": open(sys.argv[2],"w").write(ev.get("result") or "")' "$RUN/out" "$RUN/answer.txt"
  fi
  if [ -f "$RUN/snap-before.txt" ]; then
    diff "$RUN/snap-before.txt" "$RUN/snap-after.txt" > "$RUN/snap-diff.txt"; echo "diff_exit=$?" >> "$RUN/snap-diff.txt"
  fi
  (cd "$PROJ" && git status --short) > "$RUN/git-status-before-cleanup.txt"
  (cd "$PROJ" && git diff) > "$RUN/script.diff"
  # この回に置いた分けたファイルとフォルダを消し、.daihon/ の下が git status に出ないことを残す
  rm -rf "$PDIR"
  rmdir "$PROJ/.daihon/sakka/prompts" "$PROJ/.daihon/sakka" "$PROJ/.daihon" 2>/dev/null
  (cd "$PROJ" && git status --short) > "$RUN/git-status-after-cleanup.txt"
  (cd "$PROJ" && { find .daihon 2>/dev/null || true; }) > "$RUN/daihon-dir-after-cleanup.txt"
  claude --version > "$RUN/claude-version.txt" 2>&1
  sw_vers > "$RUN/os.txt" 2>&1
  # 記録の中のホームディレクトリを $HOME に置き換える
  for f in "$RUN"/out "$RUN"/stderr.txt "$RUN"/markers.json "$RUN"/arg-kickoff.txt "$RUN"/answer.txt; do
    [ -f "$f" ] && sed -i '' "s#$HOME#\$HOME#g" "$f"
  done
  echo "$RUN"
}

case "$case_" in
  p1)  # 読むだけの 1 回きり
    prep list k1
    call claude -p --permission-mode plan "$K" "${SJ[@]}"
    ;;
  p2)  # 書く 1 回きり（Sakka の既定の許し）
    prep line k1
    snap > "$RUN/snap-before.txt"
    call claude -p "$K" --permission-mode acceptEdits --allowedTools "$WRITE_TOOLS" "${SJ[@]}"
    snap > "$RUN/snap-after.txt"
    ;;
  p3)  # システムの指示の口にも載せた読むだけの 1 回きり
    prep list k3
    call claude -p --permission-mode plan --append-system-prompt "$K" "$K" "${SJ[@]}"
    ;;
  p4)  # システムの指示の口にも載せた対話の起動。擬似端末で何も打たずに最初の画面を取る
    prep list k3
    argsizes claude --append-system-prompt "$K" "$K"
    python3 -I "$HERE/pty-capture.py" 15 "$RUN/pty.raw" "$PROJ" -- claude --append-system-prompt "$K" "$K" > "$RUN/pty.json"
    python3 -I "$HERE/screen.py" "$RUN/pty.raw" | sed "s#$HOME#\$HOME#g" > "$RUN/screen.txt"
    rm -f "$RUN/pty.raw"   # 生の出力にはホームのパスが入るので、読める画面だけ残す
    ;;
  p5r) # 道具の側で確かめる形・読むだけ（p3 の形＋SAKKA-READ）
    prep list k5
    call claude -p --permission-mode plan --append-system-prompt "$K" "$K" "${SJ[@]}"
    ;;
  p5w) # 道具の側で確かめる形・書く（＋sakka-questions）
    prep line-q k5
    snap > "$RUN/snap-before.txt"
    call claude --append-system-prompt "$K" -p "$K" --permission-mode acceptEdits --allowedTools "$WRITE_TOOLS" "${SJ[@]}"
    snap > "$RUN/snap-after.txt"
    ;;
  p6)  # 最後のファイルの Read を断る
    prep list k5
    BLOCKED="$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["names"][-1])' "$RUN/markers.json")"
    DENY="Read(/$PDIR/$BLOCKED) Read(./.daihon/sakka/prompts/$RUNDIR_NAME/$BLOCKED)"
    echo "$BLOCKED" > "$RUN/blocked.txt"
    call claude -p --permission-mode plan --append-system-prompt "$K" "$K" --disallowedTools "$DENY" "${SJ[@]}"
    ;;
  *) echo "unknown case: $case_" >&2; exit 2 ;;
esac
finish
