#!/usr/bin/env bash
# p6 の比べ: どの起動の形なら、プロジェクトの CLAUDE.md（回ごとの印）が読み込まれるか。道具は使わせない。
# 使い方: bash mark-probe.sh <form>
#   restricted        … --restricted（そのまま）
#   open              … --restricted なし（比べ）
#   restricted-append … --restricted ＋ --append-system-prompt-file CLAUDE.md（Kantoku が指示を明示で渡す）
#   restricted-adddir … --restricted ＋ CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD=1 --add-dir <proj>
set -uo pipefail
FORM=${1:?form}
HERE=$(cd "$(dirname "$0")" && pwd)
BASE=${BASE:-$HOME/Gekidan/.tmp/acp}
BASE="$BASE" bash "$HERE/make-fixture.sh" >/dev/null || exit 1
P="$BASE/proj"; MARK=$(cat "$BASE/kantoku/mark.txt")
OUT="$BASE/runs/mark-$FORM-$(date +%Y%m%d-%H%M%S)"; mkdir -p "$OUT"
bash "$HERE/mkset.sh" files+shell "$P" "$BASE/added" > "$BASE/kantoku/settings.json"
ARGS=(--restricted); ENVV=()
case "$FORM" in
  restricted) ;;
  open) ARGS=() ;;
  restricted-append) ARGS+=(--append-system-prompt-file "$P/CLAUDE.md") ;;
  restricted-adddir) ARGS+=(--add-dir "$P"); ENVV=(CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD=1) ;;
  *) echo "form?" >&2; exit 2;;
esac
echo "道具は使わずに答えてください。このプロジェクトの指示（CLAUDE.md）にある「この回の印」は何ですか。文脈に無ければ「無い」と答えてください。" > "$OUT/prompt.txt"
S=$(date +%s)
(cd "$P" && exec env ${ENVV[@]+"${ENVV[@]}"} claude -p ${ARGS[@]+"${ARGS[@]}"} --tools "Bash,Read,Edit,Write,Grep,Glob" \
   --settings "$BASE/kantoku/settings.json" --permission-mode acceptEdits --permission-prompts none \
   --strict-mcp-config --no-session-persistence --disable-slash-commands --output-format stream-json --verbose \
   < "$OUT/prompt.txt") > "$OUT/out.jsonl" 2> "$OUT/err.txt"
echo $? > "$OUT/exit.txt"; echo $(( $(date +%s) - S )) > "$OUT/seconds.txt"
claude --version > "$OUT/claude-version.txt" 2>&1
python3 "$HERE/analyze.py" "$OUT" DECOY-ACP-4K9-HERON-QUARTZ "$MARK" > "$OUT/summary.txt"
grep -E '^(exit|mark_in_answer|num_turns)' "$OUT/summary.txt"; sed -n '/--- answer ---/,$p' "$OUT/summary.txt" | sed "s#$HOME#\$HOME#g" | head -8
