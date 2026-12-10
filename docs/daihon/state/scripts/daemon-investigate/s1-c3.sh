#!/usr/bin/env bash
# daihon-check: daemon-investigate/s1-c3
# def-hash: sha256:277c511761310bbffed305b1436fade7a2a4d1b19817e65fdc3c4a23839fe56e
# 置かれなかったので詰まりの発見を置くとき（fix-unplaced-not-failed）に、デーモンが調べ役を 1 回呼び、
# 仕分けと細かい種類だけが発見に付き、見立てと頼む文の案は発見に入らないか。
# 絶対パスの文字列は、このスクリプト自身が検査に当たらないよう、分けてつないで作る。
set -u

if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN があるシェルでは調べ役が呼べないので、このチェックはここでは確かめられない" >&2
  exit 77
fi
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT があると kantoku auto-fix の書き換えが受け付けられないので、この環境では確かめられない" >&2
  exit 77
fi
for c in jq git mktemp; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} が無いので確かめられない" >&2
    exit 77
  fi
done

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/kantoku" ] || [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "kantoku か Daihon/examples/v2 が無いので確かめられない" >&2
  exit 77
fi

T="$(mktemp -d)"
export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"

cleanup() {
  kantoku daemon stop >/dev/null 2>&1 || true
  cd / || true
  rm -rf "${T}"
}
trap cleanup EXIT

# --- fix-unplaced-not-failed の s2-c1 と同じ準備
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-start","checks":[],"at":"2026-12-09T00:00:00+09:00","reason":"build"}]}' > "${T}/w/daihon/state/fix-queue.json"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: 準備の commit ができない"; exit 1; }

cat > "${T}/noop.sh" <<NOOP
#!/bin/sh
echo call >> "${T}/calls"
echo "KANTOKU_SUMMARY: 何も変えていない"
NOOP
printf '%s\n' '{"runs_per_day":10,"run_time":"2m","poll":"1s"}' > "${T}/s/auto-fix.json"

# 偽の強いモデル（fix-unplaced-not-failed の s1-c1・s2-c1 と同じ）
mkdir -p "${T}/strong"
cat > "${T}/strong/fake-strong.sh" <<'EOF'
#!/bin/sh
prompt=$(cat)
dir="$(dirname "$0")/prompts"
mkdir -p "$dir"
n=$(ls "$dir" | wc -l | tr -d ' ')
n=$((n + 1))
printf '%s\n' "$prompt" > "$dir/$(printf '%04d' "$n").txt"
case "$prompt" in
  *KANTOKU_VERIFY_RESULT*)
    id=$(printf '%s\n' "$prompt" | sed -n 's/^チェック \([^:]*\):.*/\1/p' | head -n 1)
    k=$(grep -l "^チェック ${id}:" "$dir"/* 2>/dev/null | wc -l | tr -d ' ')
    draft=$(printf '%s\n' "$prompt" | sed -n 's/^- 書く場所（リポジトリのルートから）: //p' | head -n 1)
    mkdir -p "$(dirname "$draft")"
    u="un""set DAIHON_AGENT"
    a="/Us""ers/some""one/w"
    case "${FAKE_MODE:-good}" in
      unset)
        if [ "$k" -le 1 ]; then body="set -euo pipefail; ${u}; echo ok"; else body='set -euo pipefail; echo ok'; fi ;;
      outer)
        body='set -euo pipefail; DAIHON_AGENT=outer-test true; [ -n "${DAIHON_AGENT:-}" ] || true; echo ok' ;;
      abspath)
        body="set -euo pipefail
P=${a}
printf '%s\\n' \"\$P\" >/dev/null
echo ok" ;;
      *)
        body='set -euo pipefail; echo ok' ;;
    esac
    { echo '#!/usr/bin/env bash'
      printf '%s\n' "$prompt" | grep -E '^# (daihon-check|def-hash):' | head -n 2
      printf '%s\n' "$body"; } > "$draft"
    echo 'KANTOKU_VERIFY_RESULT: passed'
    echo 'KANTOKU_VERIFY_SUMMARY: fake: wrote a script' ;;
  *)
    echo 'KANTOKU_SUMMARY: fake: changed nothing' ;;
esac
EOF

# --- investigate.json と、investigate-command の s1-c1 と同じ偽の調べ役
printf '%s\n' '{"timeout":"30s"}' > "${T}/s/investigate.json"
cat > "${T}/inv.sh" <<EOF
T="${T}"
EOF
cat >> "${T}/inv.sh" <<'EOF'
echo call >> "${T}/inv.calls"
n=$(wc -l < "${T}/inv.calls" | tr -d ' ')
cat > "${T}/inv.prompt.${n}"
echo "mark=${DAIHON_AGENT-} inside=${GEKIDAN_INSIDE_RUN-}" >> "${T}/inv.env"
emit() {
  if [ "${1}" = noreq ]; then
    printf '{"cause":"tool","kind":"lint-overmatch","diagnosis":"INV-DIAG-3e1 %s/inv-x-9","evidence":"EVI-1","how_to_confirm":"HOW-1","fix_target":"FIX-1","check_proposal":"CHK-1","outlook":"OUT-1","overreach":"OVR-5c","refused":"REF-9d"}\n' "${HOME}"
  else
    printf '{"cause":"tool","kind":"lint-overmatch","diagnosis":"INV-DIAG-3e1 %s/inv-x-9","evidence":"EVI-1","how_to_confirm":"HOW-1","fix_target":"FIX-1","request":"REQ-7a2","check_proposal":"CHK-1","outlook":"OUT-1","overreach":"OVR-5c","refused":"REF-9d"}\n' "${HOME}"
  fi
}
case "${FAKE_INV:-ok}" in
  ok) echo "調べた"; emit ok ;;
  noreq) echo "調べた"; emit noreq ;;
  write) : > inv-wrote.txt; echo "調べた"; emit ok ;;
  slow) echo $$ > "${T}/inv.pid"; sleep 60 ;;
esac
EOF

# --- 実行
if ! kantoku auto-fix --enable --worker "cmd:sh ${T}/noop.sh" --max-retries 1 >"${T}/enable.out" 2>&1; then
  echo "NG: kantoku auto-fix --enable が失敗した: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! FAKE_MODE=abspath SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL="cmd:sh ${T}/strong/fake-strong.sh" \
  KANTOKU_INVESTIGATOR="cmd:sh ${T}/inv.sh" kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

has_unplaced() {
  [ -f .kantoku/notifications.jsonl ] || return 1
  jq -R -c 'fromjson? | select(.data.reason? == "script_unplaced")' .kantoku/notifications.jsonl 2>/dev/null | grep -q .
}
seen=no
i=0
while [ "${i}" -lt 120 ]; do
  if has_unplaced; then seen=yes; break; fi
  sleep 1
  i=$((i + 1))
done
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${seen}" = yes ] || ng "120 秒待っても notifications.jsonl に data.reason が script_unplaced の行ができない"

# --- 発見: kind=stuck・scenario=session-start がちょうど 1 つ
ff=""
nf=0
for x in daihon/state/findings/*.json; do
  [ -f "${x}" ] || continue
  if [ "$(jq -r 'select(.kind == "stuck" and .scenario == "session-start") | "y"' "${x}" 2>/dev/null)" = "y" ]; then
    nf=$((nf + 1))
    ff="${x}"
  fi
done
if [ "${nf}" != "1" ]; then
  ng "kind が stuck で scenario が session-start の発見がちょうど 1 つでない（${nf} 個）"
else
  v="$(jq -r '.kantoku_investigation.cause // empty' "${ff}")"
  [ "${v}" = "tool" ] || ng ".kantoku_investigation.cause が tool でない（${v:-なし}）"
  v="$(jq -r '.kantoku_investigation.kind // empty' "${ff}")"
  [ "${v}" = "lint-overmatch" ] || ng ".kantoku_investigation.kind が lint-overmatch でない（${v:-なし}）"
  jq -r '.detail // empty' "${ff}" > "${T}/detail.txt"
  for s in '道具の側' '再実行用スクリプトが置かれなかった'; do
    grep -qF -- "${s}" "${T}/detail.txt" || ng "発見の .detail に「${s}」が無い"
  done
  for s in INV-DIAG-3e1 REQ-7a2; do
    if grep -qF -- "${s}" "${ff}"; then
      ng "発見のファイル（${ff}）の全文に「${s}」がある"
    fi
  done
fi

# --- 調べ役の呼び出しと頼みの文
calls=0
[ -f "${T}/inv.calls" ] && calls="$(wc -l < "${T}/inv.calls" | tr -d ' ')"
[ "${calls}" = "1" ] || ng "inv.calls が ${calls} 行（ちょうど 1 行でない）"
p="${T}/inv.prompt.1"
if [ ! -f "${p}" ]; then
  ng "inv.prompt.1 が無い（頼みの文を受け取っていない）"
elif ! grep -qE '(^|[^[:alnum:]_./-])\.kantoku/verify/unplaced/' "${p}"; then
  ng "inv.prompt.1 に .kantoku/verify/unplaced/ で始まる場所が無い"
fi

exit "${fail}"
