#!/usr/bin/env bash
# daihon-check: auto-fix-branches-merge/s1-c2
# def-hash: sha256:66fe730ef68ecc087c36a34de284a98c2e8561ee59f23d653590117b77760b9b
# 準備 M で判断待ちを置かせ、先に入った別の直しのせいで担当のシナリオの再実行用スクリプトが落ちる dev に見立ててから、
# ページの「dev に入れる」を送り、入れずに（dev はそのまま）ブランチを残して順番待ちに戻すことを確かめる
set -u

ROOT="$(pwd)"
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "エージェントの目印（DAIHON_AGENT）がある環境では kantoku auto-fix --enable とページの記録が断るので確かめられない"
  exit 77
fi
for c in jq curl perl git; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が無いので確かめられない"; exit 77; }
done
if [ ! -x "${ROOT}/.tools/bin/kantoku" ] || [ ! -x "${ROOT}/.tools/bin/daihon" ] || [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "kantoku・daihon か Daihon/examples/v2 が無いので確かめられない"
  exit 77
fi
PORT=18816
if curl -s --max-time 2 -o /dev/null "http://127.0.0.1:${PORT}/" 2>/dev/null; then
  echo "ポート ${PORT} をすでにほかのプロセスが使っている"
  exit 77
fi

T="$(mktemp -d)"
export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"

SERVER_PID=""
cleanup() {
  if [ -n "${SERVER_PID}" ] && kill -0 "${SERVER_PID}" 2>/dev/null; then
    kill -KILL "${SERVER_PID}" 2>/dev/null
    wait "${SERVER_PID}" 2>/dev/null
  fi
  kantoku daemon stop >/dev/null 2>&1 || true
  cd / || true
  rm -rf "${T}"
}
trap cleanup EXIT
trap 'exit 1' INT TERM

wait_decisions() {
  # $1 = 待つ長さ、$2 = 秒数の上限
  i=0
  while [ "${i}" -lt "$2" ]; do
    n="$(kantoku daemon status --json 2>/dev/null | jq -r '(.auto_fix.repos[0].decisions // []) | length' 2>/dev/null)"
    [ "${n}" = "$1" ] && return 0
    sleep 1
    i=$((i + 1))
  done
  return 1
}

# ---- 準備 M（daemon-auto-merge の s2-c1 と同じ） ----
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
printf '%s\n' '# notes' > "${T}/w/notes.md"
printf '%s\n' '[auto_merge]' 'doc_edits = false' >> "${T}/w/.daihon.toml"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
# 準備 H（fix-verdict-all-auto の s2-c1）: 写しの session-handoff から s1-c1 を除く
H="${T}/h"; mkdir -p "${H}"
awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${H}/sh.md" && cp "${H}/sh.md" daihon/scenarios/session-handoff.md && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json && rm -f daihon/state/scripts/session-handoff/s1-c1.sh || { echo "NG: 準備 H ができない"; exit 1; }
rm -rf "${H}"
git init -q -b dev && git config user.name t && git config user.email t@example.invalid \
  && git add -A && git commit -qm base \
  || { echo "NG: 準備の commit ができない"; exit 1; }

# 偽の開発役（前からある文書 notes.md を書き足す）
cat > "${T}/doc.sh" <<DOC
#!/bin/sh
echo call >> "${T}/calls"
touch fixed.txt
echo more >> notes.md
echo "KANTOKU_SUMMARY: notes.md を書き足した"
DOC
printf '%s\n' '{"runs_per_day":5,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"

kantoku auto-fix --enable --worker "cmd:sh ${T}/doc.sh" --max-retries 1 >"${T}/enable.out" 2>&1
code=$?
if [ "${code}" != "0" ]; then
  echo "NG: kantoku auto-fix --enable が exit=${code} で終わった: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! SAMPLE_CLI_FULL=1 kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi
wait_decisions 1 60
sleep 3
kantoku daemon status --json > "${T}/st0.json" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1
F="$(jq -r '.auto_fix.repos[0].decisions[0].finding // empty' "${T}/st0.json" 2>/dev/null)"
if [ -z "${F}" ]; then
  echo "NG: 判断待ちが置かれない（.auto_fix.repos[0].decisions[0].finding が無い）"
  exit 1
fi

# ---- 先に入った別の直しのせいで、担当のシナリオが通らなくなったことに見立てる ----
sf="daihon/state/scripts/session-handoff/s2-c1.sh"
[ -f "${sf}" ] || { echo "NG: ${sf} が無い"; exit 1; }
{ head -n 1 "${sf}"; echo 'echo "NG: 試しで落とす" >&2; exit 1'; tail -n +2 "${sf}"; } > "${T}/s2c1.tmp" \
  && cp "${T}/s2c1.tmp" "${sf}" \
  || { echo "NG: 再実行用スクリプトに 1 行を差し込めない"; exit 1; }
if ! git add daihon/state/scripts || ! git commit -qm break; then
  echo "NG: 見立ての commit（break）ができない"
  exit 1
fi
B="$(git -C "${T}/w" rev-parse dev)"

jq '.runs_per_day = 1' "${T}/s/auto-fix.json" > "${T}/af.tmp" && cp "${T}/af.tmp" "${T}/s/auto-fix.json" \
  || { echo "NG: auto-fix.json の runs_per_day を 1 にできない"; exit 1; }

# ---- デーモンを動かし、ページから「dev に入れる」を送る ----
if ! SAMPLE_CLI_FULL=1 kantoku daemon start >"${T}/start2.out" 2>&1; then
  echo "NG: 2 回目の kantoku daemon start が失敗した: $(tail -n 3 "${T}/start2.out" | tr '\n' ' ')"
  exit 1
fi

daihon view --serve --port "${PORT}" > "${T}/serve.txt" 2>&1 &
SERVER_PID=$!
ready=0
for _ in $(seq 1 100); do
  if curl -s --max-time 1 -o /dev/null "http://127.0.0.1:${PORT}/" 2>/dev/null; then ready=1; break; fi
  kill -0 "${SERVER_PID}" 2>/dev/null || break
  sleep 0.1
done
if [ "${ready}" != "1" ]; then
  echo "NG: daihon view --serve が待ち受けない: $(head -c 300 "${T}/serve.txt" | tr '\n' ' ')"
  exit 1
fi
curl -s --max-time 5 "http://127.0.0.1:${PORT}/" > "${T}/page.html"
[ -s "${T}/page.html" ] || { echo "NG: curl でページが取れない（page.html が空）"; exit 1; }

token="$(perl -ne 'if (/<body\b[^>]*\bdata-token="([^"]*)"/) { print $1; exit 0 }' "${T}/page.html")"
[ -n "${token}" ] || { echo "NG: page.html に合言葉（<body data-token>）が埋め込まれていない"; exit 1; }

FID="${F}" perl -0ne '
  sub unesc { my $s = shift; $s =~ s/&quot;/"/g; $s =~ s/&#39;/\x27/g; $s =~ s/&lt;/</g; $s =~ s/&gt;/>/g; $s =~ s/&amp;/&/g; return $s; }
  my $id = $ENV{FID};
  while (/<button\b([^>]*)>/sg) {
    my $attr = $1;
    next unless $attr =~ /data-do="choose"/;
    next unless index($attr, "data-finding=\"$id\"") >= 0;
    next unless $attr =~ /data-choice="dev に入れる"/;
    while ($attr =~ /\bdata-([a-z0-9_-]+)="([^"]*)"/g) { print "$1\t" . unesc($2) . "\n"; }
    exit 0;
  }
' "${T}/page.html" > "${T}/button.txt"
if [ ! -s "${T}/button.txt" ]; then
  echo "NG: ページに、判断待ちの発見（${F}）のカードの「dev に入れる」のボタンが無い"
  exit 1
fi

set -- --data-urlencode "token=${token}"
while IFS="$(printf '\t')" read -r k v; do
  set -- "$@" --data-urlencode "${k}=${v}"
done < "${T}/button.txt"
pcode="$(curl -s --max-time 5 -o "${T}/post.json" -w '%{http_code}' -X POST "$@" "http://127.0.0.1:${PORT}/record")"

kill -INT "${SERVER_PID}" 2>/dev/null
for _ in $(seq 1 50); do
  kill -0 "${SERVER_PID}" 2>/dev/null || break
  sleep 0.1
done
if ! kill -0 "${SERVER_PID}" 2>/dev/null; then
  wait "${SERVER_PID}" 2>/dev/null
  SERVER_PID=""
fi
case "${pcode}" in
  2*) : ;;
  *) echo "NG: 送った「dev に入れる」に 2 で始まる番号が返らない（${pcode}: $(head -c 300 "${T}/post.json" | tr '\n' ' ')）"; exit 1 ;;
esac

wait_decisions 0 60
sleep 3
kantoku daemon status --json > "${T}/st.json" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1

# ---- 確かめる ----
fail=0
ng() { echo "NG: $*"; fail=1; }

now="$(git rev-parse dev 2>/dev/null)"
[ "${now}" = "${B}" ] || ng "git rev-parse dev が B と違う（B=${B}、今=${now:-なし}）"

gs="$(LC_ALL=C git status 2>&1)"
if printf '%s\n' "${gs}" | grep -qE 'You have unmerged paths|still merging|Unmerged paths|git merge --abort'; then
  ng "git status に merge の途中の印がある"
fi
git rev-parse -q --verify MERGE_HEAD >/dev/null 2>&1 && ng "git status に merge の途中の印がある（MERGE_HEAD がある）"

git rev-parse --verify -q auto-fix/session-handoff >/dev/null 2>&1 || ng "git rev-parse --verify -q auto-fix/session-handoff が失敗する（ブランチが残っていない）"

nf=".kantoku/notifications.jsonl"
hit=""
if [ -f "${nf}" ]; then
  hit="$(jq -R -r 'fromjson? | select(.data.reason? == "merge_recheck_failed") | select(([.data.unpassed?] | flatten | map(tostring)) | index("session-handoff/s2-c1")) | tostring' "${nf}" 2>/dev/null || true)"
fi
if [ -z "${hit}" ]; then
  rs="$( [ -f "${nf}" ] && jq -R -r 'fromjson? | .data.reason? // empty' "${nf}" 2>/dev/null | sort -u | tr '\n' ' ')"
  ng ".kantoku/notifications.jsonl に data.reason が merge_recheck_failed で data.unpassed に session-handoff/s2-c1 がある行が無い（ある reason: ${rs:-なし}）"
fi

sel='[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff")][0]'
st="$(jq -r "${sel} | if . == null then empty else (.stopped | tostring) end" "${T}/st.json" 2>/dev/null)"
[ "${st}" = "false" ] || ng "st.json で session-handoff の stopped が false でない（${st:-なし}）"
fl="$(jq -r "${sel} | if . == null then empty else (.failures | tostring) end" "${T}/st.json" 2>/dev/null)"
[ "${fl}" = "0" ] || ng "st.json で session-handoff の failures が 0 でない（${fl:-なし}）"

qj="$(kantoku fix --queue --json 2>/dev/null)"
qn="$(printf '%s' "${qj}" | jq -r '[.. | objects | select(.scenario? == "session-handoff")] | length' 2>/dev/null)"
[ -n "${qn}" ] && [ "${qn}" -gt 0 ] 2>/dev/null || ng "kantoku fix --queue --json に session-handoff の項目が無い（$(printf '%s' "${qj}" | tr '\n' ' ' | head -c 200)）"

exit "${fail}"
