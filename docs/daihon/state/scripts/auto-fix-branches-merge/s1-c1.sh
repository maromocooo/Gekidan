#!/usr/bin/env bash
# daihon-check: auto-fix-branches-merge/s1-c1
# def-hash: sha256:8846da3365deb9237c9ee6e12abcda702c7cf3d0d280c17f580cfed91f586bf5
# 準備 M で判断待ちを置かせ、別の直しが先に dev に入った（状態の記録が書き換わった）ことに見立ててから、
# ページの「dev に入れる」を送り、状態の記録だけがぶつかるブランチが dev に入ることを確かめる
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
PORT=18815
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
B="$(git -C "${T}/w" rev-parse dev)"
echo "B=${B}" > "${T}/b.txt"

# ---- 別の直しが先に dev に入ったことに見立てる ----
SAMPLE_CLI_FULL=1 kantoku watch --root . --once --no-model --force > "${T}/watch.out" 2>&1
echo other > other.txt
if ! git add other.txt daihon/state/scenarios || ! git commit -qm other; then
  echo "NG: 見立ての commit（other）ができない"
  exit 1
fi
git merge-tree --write-tree --name-only dev auto-fix/session-handoff > "${T}/mt.txt" 2>&1; echo "mt=$?" >> "${T}/mt.txt"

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

last="$(tail -n 1 "${T}/mt.txt")"
[ "${last}" = "mt=1" ] || ng "mt.txt の最後の行が mt=1 でない（${last:-なし}）"
# --name-only の出力: 1 行目は木、2 行目から空行までがぶつかったファイル
names="$(sed '$d' "${T}/mt.txt" | awk 'NR==1{next} /^$/{exit} {print}')"
if [ "${last}" = "mt=1" ]; then
  [ -n "${names}" ] || ng "mt.txt にぶつかったファイルの名前が出ていない"
fi
bad="$(printf '%s\n' "${names}" | grep -v '^$' | grep -v '^daihon/state/' || true)"
[ -z "${bad}" ] || ng "merge-tree でぶつかったファイルに daihon/state/ で始まらないものがある: $(printf '%s' "${bad}" | tr '\n' ' ')"

np="$(git log -1 --format=%P dev 2>/dev/null | wc -w | tr -d ' ')"
[ "${np}" = "2" ] || ng "git log -1 --format=%P dev の親が 2 つでない（${np:-0} つ）"

l2="$(git show dev:notes.md 2>/dev/null | sed -n '2p')"
[ "${l2}" = "more" ] || ng "git show dev:notes.md の 2 行目が more でない（${l2:-なし}）"
ot="$(git show dev:other.txt 2>/dev/null)"
[ "${ot}" = "other" ] || ng "git show dev:other.txt が other でない（${ot:-なし}）"
git ls-tree -r --name-only dev 2>/dev/null | grep -qxF 'fixed.txt' || ng "git ls-tree -r --name-only dev に fixed.txt が無い"

cm="$(git grep -n '^<<<<<<<' dev -- daihon/state 2>/dev/null || true)"
[ -z "${cm}" ] || ng "dev の daihon/state にぶつかりの印がある: $(printf '%s' "${cm}" | head -n 3 | tr '\n' ' ')"

nj=0
while IFS= read -r f; do
  [ -n "${f}" ] || continue
  nj=$((nj + 1))
  git show "dev:${f}" 2>/dev/null | jq -e . >/dev/null 2>&1 || ng "git show dev:${f} を jq -e . で読めない"
done <<EOF
$(git ls-tree -r --name-only dev daihon/state/scenarios 2>/dev/null)
EOF
[ "${nj}" -gt 0 ] || ng "git ls-tree -r --name-only dev daihon/state/scenarios が何も出さない"

s21="$(git show dev:daihon/state/scenarios/session-handoff.json 2>/dev/null | jq -r '.checks["s2-c1"].result.state // empty' 2>/dev/null)"
[ "${s21}" = "passed" ] || ng "dev の session-handoff.json の s2-c1 の result.state が passed でない（${s21:-なし}）"

other="$(git status --porcelain 2>/dev/null | grep -v '^.. "\{0,1\}\.kantoku/' | grep -v '^.. "\{0,1\}daihon/state/' || true)"
[ -z "${other}" ] || ng "git status --porcelain に .kantoku/ と daihon/state/ のどちらでも始まらない行がある: $(printf '%s' "${other}" | tr '\n' ' ')"
gs="$(LC_ALL=C git status 2>&1)"
if printf '%s\n' "${gs}" | grep -qE 'You have unmerged paths|still merging|Unmerged paths|git merge --abort'; then
  ng "git status に merge の途中の印がある"
fi
git rev-parse -q --verify MERGE_HEAD >/dev/null 2>&1 && ng "git status に merge の途中の印がある（MERGE_HEAD がある）"

daihon validate > "${T}/validate.out" 2>&1
vc=$?
[ "${vc}" = "0" ] || ng "daihon validate が exit=${vc} で終わった: $(tail -n 3 "${T}/validate.out" | tr '\n' ' ')"

sel='[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff")][0]'
st="$(jq -r "${sel} | if . == null then empty else (.stopped | tostring) end" "${T}/st.json" 2>/dev/null)"
[ "${st}" = "false" ] || ng "st.json で session-handoff の stopped が false でない（${st:-なし}）"

nf=".kantoku/notifications.jsonl"
hit=""
mf=""
if [ -f "${nf}" ]; then
  hit="$(jq -R -r 'fromjson? | select(.data.reason? == "merged") | tostring' "${nf}" 2>/dev/null | grep -F 'session-handoff' || true)"
  mf="$(jq -R -r 'fromjson? | select(.data.reason? == "merge_failed") | tostring' "${nf}" 2>/dev/null || true)"
fi
[ -n "${hit}" ] || ng ".kantoku/notifications.jsonl に data.reason が merged で session-handoff を含む行が無い"
[ -z "${mf}" ] || ng ".kantoku/notifications.jsonl に data.reason が merge_failed の行がある: $(printf '%s' "${mf}" | head -n 1 | head -c 300)"

exit "${fail}"
