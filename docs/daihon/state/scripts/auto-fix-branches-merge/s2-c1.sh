#!/usr/bin/env bash
# daihon-check: auto-fix-branches-merge/s2-c1
# def-hash: sha256:1a0bc14992be529d2cf53d35b29a7a71142b4c41068721e8213889f83112332a
# 準備 M で判断待ちを置かせ、ブランチの直しと同じ行（notes.md）を変えた別の直しが先に dev に入ったことに見立ててから、
# 判断待ちがきれいに入らないと出ること、ページの「dev に入れる」で行を止めずにブランチを残して順番待ちに戻ることを確かめる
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
PORT=18817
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

# ---- ブランチの直しと同じ行を変えた別の直しが、先に dev に入ったことに見立てる ----
if ! { echo other >> notes.md && git add notes.md && git commit -qm other; }; then
  echo "NG: 見立ての commit（other）ができない"
  exit 1
fi
B="$(git -C "${T}/w" rev-parse dev)"

# ---- デーモンを動かし、ページから「dev に入れる」を送る ----
if ! SAMPLE_CLI_FULL=1 kantoku daemon start >"${T}/start2.out" 2>&1; then
  echo "NG: 2 回目の kantoku daemon start が失敗した: $(tail -n 3 "${T}/start2.out" | tr '\n' ' ')"
  exit 1
fi
i=0
while [ "${i}" -lt 20 ]; do
  mc="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].decisions[0].merges_cleanly | tostring' 2>/dev/null)"
  [ "${mc}" = "false" ] && break
  sleep 1
  i=$((i + 1))
done
kantoku daemon status --json > "${T}/st1.json" 2>/dev/null
kantoku daemon status > "${T}/st1.txt" 2>&1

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

nf=".kantoku/notifications.jsonl"
# $T/calls が 2 行になるまで（最大 60 秒）待つ。行が止まった知らせが出たら、もう回らないので待ちをやめる
i=0
while [ "${i}" -lt 60 ]; do
  nc="$( [ -f "${T}/calls" ] && wc -l < "${T}/calls" | tr -d ' ')"
  [ "${nc:-0}" -ge 2 ] 2>/dev/null && break
  if [ -f "${nf}" ] && jq -R -r 'fromjson? | .data.reason? // empty' "${nf}" 2>/dev/null | grep -qxE 'merge_failed|scenario_stopped'; then
    break
  fi
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon status --json > "${T}/st2.json" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1

# ---- 確かめる ----
fail=0
ng() { echo "NG: $*"; fail=1; }

c1="$(jq -r '(.auto_fix.repos[0].decisions[0].conflicts // []) | map(tostring) | index("notes.md") | tostring' "${T}/st1.json" 2>/dev/null)"
case "${c1}" in
  ''|null) ng "st1.json の .auto_fix.repos[0].decisions[0].conflicts に notes.md が無い（$(jq -c '.auto_fix.repos[0].decisions[0] | {merges_cleanly, conflicts}' "${T}/st1.json" 2>/dev/null | head -c 200)）" ;;
esac

ln="$(grep -F 'dev にきれいに入らない' "${T}/st1.txt" 2>/dev/null || true)"
if [ -z "${ln}" ]; then
  ng "st1.txt に「dev にきれいに入らない」を含む行が無い"
elif ! printf '%s\n' "${ln}" | grep -qF 'notes.md'; then
  ng "st1.txt の「dev にきれいに入らない」を含む行に notes.md が無い: $(printf '%s' "${ln}" | head -n 1)"
fi

if [ -f "${nf}" ]; then
  ndc="$(jq -R -r 'fromjson? | select(.data.reason? == "decision_conflict") | "x"' "${nf}" 2>/dev/null | wc -l | tr -d ' ')"
  mcl="$(jq -R -r 'fromjson? | select(.data.reason? == "merge_conflict") | select(.data.branch? == "auto-fix/session-handoff") | select(([.data.conflicts?] | flatten | map(tostring)) | index("notes.md")) | tostring' "${nf}" 2>/dev/null || true)"
  bad="$(jq -R -r 'fromjson? | select(.data.reason? == "merge_failed" or .data.reason? == "scenario_stopped") | .data.reason' "${nf}" 2>/dev/null | sort -u | tr '\n' ' ')"
  rs="$(jq -R -r 'fromjson? | .data.reason? // empty' "${nf}" 2>/dev/null | sort -u | tr '\n' ' ')"
else
  ndc=0; mcl=""; bad=""; rs=""
fi
[ "${ndc}" = "1" ] || ng ".kantoku/notifications.jsonl に data.reason が decision_conflict の行がちょうど 1 つでない（${ndc} 行。ある reason: ${rs:-なし}）"
if [ -z "${mcl}" ]; then
  ng ".kantoku/notifications.jsonl に data.reason が merge_conflict で data.conflicts に notes.md、data.branch が auto-fix/session-handoff の行が無い（ある reason: ${rs:-なし}）"
elif ! printf '%s\n' "${mcl}" | grep -qF 'ぶつかった'; then
  ng "merge_conflict の知らせの行の本文に「ぶつかった」が無い: $(printf '%s' "${mcl}" | head -n 1 | head -c 300)"
fi
[ -z "${bad}" ] || ng ".kantoku/notifications.jsonl に data.reason が merge_failed か scenario_stopped の行がある（${bad}）"

h1="$(git log --format=%H dev 2>/dev/null | head -n 1)"
[ "${h1}" = "${B}" ] || ng "git log --format=%H dev の最初の行が B と違う（B=${B}、今=${h1:-なし}）"
nt="$(git show dev:notes.md 2>/dev/null)"
want="$(printf '%s\n' '# notes' 'other')"
[ "${nt}" = "${want}" ] || ng "git show dev:notes.md が「# notes」と「other」の 2 行でない（$(printf '%s' "${nt}" | tr '\n' '|')）"

gs="$(LC_ALL=C git status 2>&1)"
if printf '%s\n' "${gs}" | grep -qE 'You have unmerged paths|still merging|Unmerged paths|git merge --abort'; then
  ng "git status に merge の途中の印がある"
fi
git rev-parse -q --verify MERGE_HEAD >/dev/null 2>&1 && ng "git status に merge の途中の印がある（MERGE_HEAD がある）"
uu="$(git status --porcelain 2>/dev/null | grep '^UU' || true)"
[ -z "${uu}" ] || ng "git status --porcelain に UU で始まる行がある: $(printf '%s' "${uu}" | tr '\n' ' ')"

git rev-parse --verify -q auto-fix/session-handoff >/dev/null 2>&1 || ng "git rev-parse --verify -q auto-fix/session-handoff が失敗する（ブランチが残っていない）"

nc="$( [ -f "${T}/calls" ] && wc -l < "${T}/calls" | tr -d ' ')"
[ "${nc:-0}" = "2" ] || ng "\$T/calls が 2 行でない（${nc:-0} 行。行が止まらずにもう 1 回回っていない）"

sel='[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff")][0]'
st="$(jq -r "${sel} | if . == null then empty else (.stopped | tostring) end" "${T}/st2.json" 2>/dev/null)"
[ "${st}" = "false" ] || ng "st2.json で session-handoff の stopped が false でない（${st:-なし}）"
fl="$(jq -r "${sel} | if . == null then empty else (.failures | tostring) end" "${T}/st2.json" 2>/dev/null)"
[ "${fl}" = "0" ] || ng "st2.json で session-handoff の failures が 0 でない（${fl:-なし}）"

exit "${fail}"
