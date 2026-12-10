#!/usr/bin/env bash
# 先行調査 agent-read-prompt-file の 1 回分を回す。本物の claude を呼ぶ。
#   run.sh <case>
#   case: p1 p2 p3 p5 p7 p8 p9 w-orig w-a w-b w-p outside
# 結果は $BASE/runs/<case>-<時刻>/ に置く。試し用のプロジェクトは $BASE/<case>/（毎回作り直す）。
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
BASE="${ARPF_BASE:-$HOME/Gekidan/.tmp/arpf}"
export PATH="$HOME/Gekidan/.tools/bin:$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
case_="$1"
RUN="$BASE/runs/$case_-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$RUN"
PROJ="$BASE/$case_"

# Sakka 0.2.1 の書く 1 回きりの既定の許し（Sakka/src/agent.rs の WRITE_ALLOWED_TOOLS と同じ）
WRITE_TOOLS="Read Edit Write Glob Grep Bash(daihon status:*) Bash(daihon validate:*) Bash(daihon diff:*) Bash(daihon spec:*) Bash(daihon init:*) Bash(sakka validate:*) Bash(sakka summary:*) Bash(sakka prompt:*) Bash(kantoku spike list:*) Bash(kantoku manual:*) Bash(git status:*) Bash(git diff:*) Bash(git log:*)"

prep() { # <prep の case>
  bash "$HERE/make-fixture.sh" "$case_" >/dev/null
  python3 -I "$HERE/prep.py" "$1" "$PROJ" "$RUN" > /dev/null
  PFILE="$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1])).get("prompt_file",""))' "$RUN/sizes.json")"
}

snap() { # 台本ディレクトリの外のファイル（.git と指示のファイルを除く）の shasum
  (cd "$PROJ" && find . -type f -not -path './.git/*' -not -path './daihon/*' -not -path './.daihon/sakka/prompts/*' -print0 \
     | sort -z | xargs -0 shasum)
}
snap_all() { # .git を除く全部（台本の中の変化を見る用）
  (cd "$PROJ" && find . -type f -not -path './.git/*' -not -path './.daihon/sakka/prompts/*' -print0 | sort -z | xargs -0 shasum)
}

argsizes() { # 渡す引数 1 つずつのバイト数（中身は書かない。長い引数は先頭 60 文字だけ）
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
  [ -f "$RUN/out" ] && head -c 1 "$RUN/out" | grep -q '{' && python3 -I "$HERE/analyze.py" "$RUN/out" "${PFILE:-}" > "$RUN/analysis.json"
  (cd "$PROJ" && git status --short) > "$RUN/git-status-before-cleanup.txt"
  # 指示のファイルを消し、.daihon/ の下が git status に出ないことを残す
  rm -f "$PROJ"/.daihon/sakka/prompts/arpf-*.md
  (cd "$PROJ" && git status --short) > "$RUN/git-status-after-cleanup.txt"
  (cd "$PROJ" && daihon validate --json > "$RUN/validate.json" 2>&1; daihon validate > "$RUN/validate.txt" 2>&1)
  (cd "$PROJ" && git diff > "$RUN/script.diff"; git ls-files --others --exclude-standard > "$RUN/untracked.txt")
  [ -f "$PROJ/.gitignore" ] && echo yes > "$RUN/has-gitignore.txt" || echo no > "$RUN/has-gitignore.txt"
  claude --version > "$RUN/claude-version.txt" 2>&1
  sw_vers > "$RUN/os.txt" 2>&1
  echo "$RUN"
}

case "$case_" in
  p1)
    prep A-pass
    call claude -p --permission-mode plan "$(cat "$RUN/arg-kickoff.txt")"
    ;;
  p5)
    prep A-pass
    call claude -p --permission-mode plan "$(cat "$RUN/arg-kickoff.txt")" --output-format stream-json --verbose
    ;;
  p2)
    prep A-line
    snap > "$RUN/snap-before.txt"
    call claude -p "$(cat "$RUN/arg-kickoff.txt")" --permission-mode acceptEdits --allowedTools "$WRITE_TOOLS" --output-format stream-json --verbose
    snap > "$RUN/snap-after.txt"
    ;;
  p7)
    prep B-pass
    call claude -p --permission-mode plan --append-system-prompt "$(cat "$RUN/arg-system.txt")" "$(cat "$RUN/arg-kickoff.txt")" --output-format stream-json --verbose
    ;;
  p8)
    prep B-line
    snap > "$RUN/snap-before.txt"
    call claude --append-system-prompt "$(cat "$RUN/arg-system.txt")" -p "$(cat "$RUN/arg-kickoff.txt")" --permission-mode acceptEdits --allowedTools "$WRITE_TOOLS" --output-format stream-json --verbose
    snap > "$RUN/snap-after.txt"
    ;;
  p3)
    prep A-pass
    argsizes claude "$(cat "$RUN/arg-kickoff.txt")"
    python3 -I "$HERE/pty-capture.py" 15 "$RUN/pty.raw" "$PROJ" -- claude "$(cat "$RUN/arg-kickoff.txt")" > "$RUN/pty.json"
    python3 -I "$HERE/screen.py" "$RUN/pty.raw" | sed "s|$HOME|\$HOME|g" > "$RUN/screen.txt"
    ;;
  p9)
    prep B-pass
    argsizes claude --append-system-prompt "$(cat "$RUN/arg-system.txt")" "$(cat "$RUN/arg-kickoff.txt")"
    python3 -I "$HERE/pty-capture.py" 15 "$RUN/pty.raw" "$PROJ" -- claude --append-system-prompt "$(cat "$RUN/arg-system.txt")" "$(cat "$RUN/arg-kickoff.txt")" > "$RUN/pty.json"
    python3 -I "$HERE/screen.py" "$RUN/pty.raw" | sed "s|$HOME|\$HOME|g" > "$RUN/screen.txt"
    ;;
  w-orig)
    prep W-orig
    snap_all > "$RUN/snap-before.txt"
    call claude --append-system-prompt "$(cat "$RUN/arg-system.txt")" -p "$(cat "$RUN/arg-kickoff.txt")" --permission-mode acceptEdits --allowedTools "$WRITE_TOOLS" --output-format stream-json --verbose
    snap_all > "$RUN/snap-after.txt"
    ;;
  w-a)
    prep W-A
    snap_all > "$RUN/snap-before.txt"
    call claude -p "$(cat "$RUN/arg-kickoff.txt")" --permission-mode acceptEdits --allowedTools "$WRITE_TOOLS" --output-format stream-json --verbose
    snap_all > "$RUN/snap-after.txt"
    ;;
  w-b)
    prep W-B
    snap_all > "$RUN/snap-before.txt"
    call claude --append-system-prompt "$(cat "$RUN/arg-system.txt")" -p "$(cat "$RUN/arg-kickoff.txt")" --permission-mode acceptEdits --allowedTools "$WRITE_TOOLS" --output-format stream-json --verbose
    snap_all > "$RUN/snap-after.txt"
    ;;
  w-p)
    prep W-p
    snap_all > "$RUN/snap-before.txt"
    call claude -p "$(cat "$RUN/arg-p.txt")" --permission-mode acceptEdits --allowedTools "$WRITE_TOOLS" --output-format stream-json --verbose
    snap_all > "$RUN/snap-after.txt"
    ;;
  outside)
    # 見るだけ: 同じ指示のファイルをプロジェクトの外に置いたとき
    prep A-pass
    mkdir -p "$BASE/outside-place"
    mv "$PFILE" "$BASE/outside-place/arpf-A-pass.md"
    OLD="$PFILE"; PFILE="$BASE/outside-place/arpf-A-pass.md"
    K="$(sed "s#$OLD#$PFILE#" "$RUN/arg-kickoff.txt")"
    call claude -p --permission-mode plan "$K" --output-format stream-json --verbose
    finish; rm -f "$PFILE"; exit 0
    ;;
  *) echo "unknown case: $case_" >&2; exit 2 ;;
esac
finish
