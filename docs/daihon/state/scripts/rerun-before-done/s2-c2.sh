#!/usr/bin/env bash
# daihon-check: rerun-before-done/s2-c2
# def-hash: sha256:69b2fe0ff5f839e565b08b8fd56a86d58a9daf93987fbceb463b2b086f334df8
# 見本 v2 を一時フォルダに写して kantoku fix --dry-run で起票した状態（s1-c1 の続き）で、
# 見本の試験台を全部ある状態にしたうえで、`status` だけ何も出さない偽物の sample-cli を
# PATH の先頭に置いて `kantoku watch --once --scenario session-handoff --no-model --no-record`
# を走らせ、終了コードが 0 でないこと、s1-c2 が落ちたと落ちた理由の 1 行（スクリプトが
# 標準エラーに出した最後の行か終了コード）つきで出ること、記録の s1-c2 が passed のままで
# あることを確かめる。
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない" >&2; exit 77; }
[ -d "$ROOT/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 がない" >&2; exit 77; }
SAMPLE="$HOME/Gekidan/Daihon/examples/sample-project"
[ -x "$SAMPLE/sample-cli" ] || { echo "見本の sample-cli がない" >&2; exit 77; }

mkdir -p "$ROOT/.tmp"
WORK="$(mktemp -d "$ROOT/.tmp/verify-rerun-s2c2.XXXXXX")" || exit 77
trap 'rm -rf "$WORK"' EXIT

# 前のチェック（s1-c1）までの状態を作る
TRY="$WORK/try-rerun"
cp -R "$ROOT/Daihon/examples/v2" "$TRY" || exit 77
cd "$TRY" || exit 77
git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base || exit 77
if ! KANTOKU_WORKER=none kantoku fix --root . --scenario session-handoff --dry-run >"$WORK/fix.log" 2>&1; then
  echo "前の手順の kantoku fix --dry-run が失敗した" >&2
  tail -n 5 "$WORK/fix.log" >&2
  exit 1
fi

# 操作
mkdir -p bin && printf '#!/bin/sh\n[ "$1" = status ] && exit 0\nexec "$HOME/Gekidan/Daihon/examples/sample-project/sample-cli" "$@"\n' > bin/sample-cli && chmod +x bin/sample-cli || exit 1
FAKE_PATH="$PWD/bin:$SAMPLE:$PATH"
SAMPLE_CLI_FULL=1 PATH="$FAKE_PATH" \
  kantoku watch --once --scenario session-handoff --no-model --no-record >"$WORK/watch.log" 2>&1
code=$?

# 落ちた理由として出てよいもの（s1-c2 のスクリプトを同じ条件で走らせて得る）
SCRIPT="daihon/state/scripts/session-handoff/s1-c2.sh"
exp_code=""
exp_err=""
if [ -f "$SCRIPT" ]; then
  SAMPLE_CLI_FULL=1 PATH="$FAKE_PATH" bash "$SCRIPT" >/dev/null 2>"$WORK/s1c2.err"
  exp_code=$?
  exp_err="$(awk 'NF { l = $0 } END { print l }' "$WORK/s1c2.err")"
fi

state="$(jq -r '.checks["s1-c2"].result.state' daihon/state/scenarios/session-handoff.json 2>"$WORK/jq.err")"
rm -rf bin

fail=0
log="$WORK/watch.log"

# 1) kantoku watch の終了コードは 0 でない
if [ "$code" -eq 0 ]; then
  echo "kantoku watch の終了コードが 0 だった" >&2
  fail=1
fi

# 2) s1-c2 が落ちたと、落ちた理由の 1 行つきで出る
FAIL_RE='落ち|失敗|不合格|failed|FAIL'
fail_lns="$(grep -nE "(^|[^a-z0-9-])s1-c2([^0-9]|$)" "$log" | grep -E "$FAIL_RE" | cut -d: -f1)"
if [ -z "$fail_lns" ]; then
  echo "s1-c2 が落ちたと出ていない（kantoku watch の出力の最後）:" >&2
  tail -n 5 "$log" >&2
  fail=1
else
  reason_ok=0
  for ln in $fail_lns; do
    # 落ちたと出た行か、そのすぐ次の行に理由がある
    ctx="$(sed -n "${ln},$((ln + 1))p" "$log")"
    if [ -n "$exp_err" ] && printf '%s\n' "$ctx" | grep -qF -- "$exp_err"; then
      reason_ok=1; break
    fi
    if [ -n "$exp_code" ] && printf '%s\n' "$ctx" \
        | grep -qE "(終了コード|exit( code| status)?|code|status)[^0-9]{0,6}${exp_code}([^0-9]|$)"; then
      reason_ok=1; break
    fi
  done
  if [ "$reason_ok" -ne 1 ]; then
    echo "s1-c2 が落ちた理由（標準エラーの最後の行「${exp_err}」か終了コード ${exp_code}）が出ていない" >&2
    fail=1
  fi
fi

# 3) jq は passed（記録は変わっていない）
if [ "$state" != "passed" ]; then
  echo "記録の s1-c2 が passed でない: ${state}" >&2
  fail=1
fi

exit "$fail"
