#!/usr/bin/env bash
# daihon-check: decision-merge-baseline/s1-c1
# def-hash: sha256:071b2ba5039b0a75f5a430a87b2381fff89f0ee37ee5471ae438e19a80ae7a7d
# daemon-auto-merge の s2-c1 と同じ準備（準備 H と、.daihon.toml の [auto_merge] doc_edits = false つき）に s2-c3 を足し、偽の強いモデルで s2-c3 のスクリプトを置かせて
# 記録だけ除いてから、1 回目の判断待ちをページ（ポート 18821）の「dev に入れる」で受け入れる。
# 続けて s2-c4 を足して置かせ、記録を落ちたものに書き換えて順番待ちに入れ、2 回目をデーモンで回し、
# 前の回で通った s2-c3 で判断待ちにならず dev に入ることを確かめる。
set -u

ROOT="$(pwd)"
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "エージェントの目印（DAIHON_AGENT）がある環境では kantoku auto-fix --enable とページの記録が断るので確かめられない"
  exit 77
fi
for c in jq curl perl git awk; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が無いので確かめられない"; exit 77; }
done
if [ ! -x "${ROOT}/.tools/bin/kantoku" ] || [ ! -x "${ROOT}/.tools/bin/daihon" ] || [ ! -d "${ROOT}/Daihon/examples/v2" ] || [ ! -x "${ROOT}/Daihon/examples/sample-project/sample-cli" ]; then
  echo "kantoku・daihon か Daihon/examples の見本が無いので確かめられない"
  exit 77
fi
PORT=18821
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

st_json() { kantoku daemon status --json 2>/dev/null; }

# ---- 準備（daemon-auto-merge の s2-c1 と同じ。.daihon.toml に [auto_merge] doc_edits = false。commit の前に準備 H と s2-c3 の行）
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
printf '%s\n' '# notes' > "${T}/w/notes.md"
# 文書だけの直しを今までどおり判断待ちにする（daemon-merge-doc-edits）
printf '%s\n' '[auto_merge]' 'doc_edits = false' >> "${T}/w/.daihon.toml"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
H="${T}/h"; mkdir -p "${H}"
awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${H}/sh.md" && cp "${H}/sh.md" daihon/scenarios/session-handoff.md && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json && rm -f daihon/state/scripts/session-handoff/s1-c1.sh || { echo "NG: 準備 H ができない"; exit 1; }
printf '%s\n' '- [auto] s2-c3: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する → 終了コード 0 で終わる' >> daihon/scenarios/session-handoff.md
git init -q -b dev && git config user.name t && git config user.email t@example.invalid \
  && git add -A && git commit -qm base \
  || { echo "NG: 準備の commit ができない"; exit 1; }

# ---- 偽の開発役（1 回目は fixed.txt と notes.md、2 回目からは fixed2.txt だけ）
cat > "${T}/two.sh" <<DOC
#!/bin/sh
if [ ! -f "${T}/calls" ]; then
  touch fixed.txt
  echo more >> notes.md
  echo call >> "${T}/calls"
  echo "KANTOKU_SUMMARY: fixed.txt を足し notes.md を書き足した"
else
  touch fixed2.txt
  echo call >> "${T}/calls"
  echo "KANTOKU_SUMMARY: fixed2.txt を足した"
fi
DOC

# ---- 偽の強いモデル（script-keep-mark の s1-c1 と同じ。FAKE_MODE=good で使う）
cat > "${T}/fake-strong.sh" <<'EOF'
#!/bin/sh
prompt=$(cat)
dir="$(dirname "$0")/prompts"
mkdir -p "$dir"
n=$(ls "$dir" | wc -l | tr -d ' ')
n=$((n + 1))
printf '%s\n' "$prompt" > "$dir/$(printf '%04d' "$n").txt"
case "$prompt" in
  *KANTOKU_VERIFY_RESULT*)
    draft=$(printf '%s\n' "$prompt" | sed -n 's/^- 書く場所（リポジトリのルートから）: //p' | head -n 1)
    mkdir -p "$(dirname "$draft")"
    body='set -euo pipefail; echo ok'
    { echo '#!/usr/bin/env bash'
      printf '%s\n' "$prompt" | grep -E '^# (daihon-check|def-hash):' | head -n 2
      printf '%s\n' "$body"; } > "$draft"
    echo 'KANTOKU_VERIFY_RESULT: passed'
    echo 'KANTOKU_VERIFY_SUMMARY: fake: wrote a script' ;;
  *)
    echo 'KANTOKU_SUMMARY: fake: changed nothing' ;;
esac
EOF

# ---- s2-c3 のスクリプトを置かせ、記録だけ除いて commit
FAKE_MODE=good KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" kantoku watch --once --scenario session-handoff --ignore-dependencies > "${T}/watch1.out" 2>&1
[ -f daihon/state/scripts/session-handoff/s2-c3.sh ] || { echo "NG: 準備の kantoku watch --once --scenario session-handoff --ignore-dependencies で s2-c3 の再実行用スクリプトが置かれない: $(grep -v '^[[:space:]]*$' "${T}/watch1.out" | head -n 1)"; exit 1; }
jq 'del(.checks["s2-c3"])' daihon/state/scenarios/session-handoff.json > "${T}/sh3.json" && cp "${T}/sh3.json" daihon/state/scenarios/session-handoff.json \
  && git add daihon && git commit -qm placed || { echo "NG: placed の commit ができない"; exit 1; }

# ---- 1 回目: daemon-auto-merge の s2-c3 と同じ流れ
printf '%s\n' '{"runs_per_day":5,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"
kantoku auto-fix --enable --worker "cmd:sh ${T}/two.sh" --max-retries 1 >"${T}/enable.out" 2>&1
code=$?
if [ "${code}" != "0" ]; then
  echo "NG: kantoku auto-fix --enable が exit=${code} で終わった: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
  exit 1
fi
if ! SAMPLE_CLI_FULL=1 kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

i=0
while [ "${i}" -lt 60 ]; do
  n="$(st_json | jq -r '(.auto_fix.repos[0].decisions // []) | length' 2>/dev/null)"
  [ "${n}" = "1" ] && break
  sleep 1
  i=$((i + 1))
done
sleep 3
st_json > "${T}/st1.json"
F="$(jq -r '.auto_fix.repos[0].decisions[0].finding // empty' "${T}/st1.json" 2>/dev/null)"
if [ -z "${F}" ]; then
  echo "NG: 1 回目に判断待ちが置かれない（.auto_fix.repos[0].decisions[0].finding が無い）: $(jq -c '.auto_fix.repos[0].last' "${T}/st1.json" 2>/dev/null)"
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

# decisions が空になるまで待ち、そのときの last.at を $T/at1 に控えて、デーモンを止める
i=0
n1=""
while [ "${i}" -lt 20 ]; do
  st_json > "${T}/st1b.json"
  n1="$(jq -r '(.auto_fix.repos[0].decisions // []) | length' "${T}/st1b.json" 2>/dev/null)"
  [ "${n1}" = "0" ] && break
  sleep 1
  i=$((i + 1))
done
jq -r '.auto_fix.repos[0].last.at // empty' "${T}/st1b.json" > "${T}/at1" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1
[ "${n1}" = "0" ] || { echo "NG: 1 回目の「dev に入れる」のあと、decisions が空にならない（${n1:-不明}）"; exit 1; }

fail=0
ng() { echo "NG: $*"; fail=1; }

# 期待 1: 1 回目のあと、s2-c3 が passed（2 回目の前に控える）
s3="$(jq -r '.checks["s2-c3"].result.state // empty' daihon/state/scenarios/session-handoff.json 2>/dev/null)"
[ "${s3}" = "passed" ] || ng "1 回目のあと、写しの session-handoff.json で s2-c3 が passed でない（${s3:-記録なし}）"

# ---- 2 回目の準備: s2-c4 を足して置かせ、記録を落ちたものに書き換え、前から落ちていた形の順番待ちにして commit
printf '%s\n' '- [auto] s2-c4: 空の SAMPLE_CLI_HOME で sample-cli init beta を実行する → 終了コード 0 で終わる' >> daihon/scenarios/session-handoff.md
SAMPLE_CLI_FULL=1 FAKE_MODE=good KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" kantoku watch --once --scenario session-handoff --ignore-dependencies > "${T}/watch2.out" 2>&1
[ -f daihon/state/scripts/session-handoff/s2-c4.sh ] || { echo "NG: 準備の kantoku watch --once --scenario session-handoff --ignore-dependencies で s2-c4 の再実行用スクリプトが置かれない: $(grep -v '^[[:space:]]*$' "${T}/watch2.out" | head -n 1)"; exit 1; }
jq '.checks["s2-c4"].result |= (.state = "failed" | .evidence.summary = "準備で落ちたことにした")' daihon/state/scenarios/session-handoff.json > "${T}/sh4.json" && cp "${T}/sh4.json" daihon/state/scenarios/session-handoff.json \
  && printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c4"],"at":"2026-12-09T00:00:00+09:00"}]}' > daihon/state/fix-queue.json \
  && git add daihon && git commit -qm second || { echo "NG: second の commit ができない"; exit 1; }

at1="$(cat "${T}/at1" 2>/dev/null)"
if ! SAMPLE_CLI_FULL=1 kantoku daemon start >"${T}/start2.out" 2>&1; then
  echo "NG: 2 回目の kantoku daemon start が失敗した: $(tail -n 3 "${T}/start2.out" | tr '\n' ' ')"
  exit 1
fi
# calls が 2 行になり、さらに last.at が at1 と違い、last.outcome が merged か decision になるまで最大 60 秒待つ
i=0
while [ "${i}" -lt 60 ]; do
  nc="$(wc -l < "${T}/calls" 2>/dev/null | tr -d ' ')"
  cur="$(st_json)"
  at="$(printf '%s' "${cur}" | jq -r '.auto_fix.repos[0].last.at // empty' 2>/dev/null)"
  oc="$(printf '%s' "${cur}" | jq -r '.auto_fix.repos[0].last.outcome // empty' 2>/dev/null)"
  if [ "${nc}" = "2" ] && [ -n "${at}" ] && [ "${at}" != "${at1}" ] && { [ "${oc}" = "merged" ] || [ "${oc}" = "decision" ]; }; then
    break
  fi
  sleep 1
  i=$((i + 1))
done
sleep 3
st_json > "${T}/st2.json"
kantoku daemon stop >/dev/null 2>&1

# 期待 2: st2.json の last.outcome が merged で、decisions が空
oc2="$(jq -r '.auto_fix.repos[0].last.outcome // empty' "${T}/st2.json" 2>/dev/null)"
[ "${oc2}" = "merged" ] || ng "st2.json の .auto_fix.repos[0].last.outcome が merged でない（${oc2:-なし}、calls は $(wc -l < "${T}/calls" 2>/dev/null | tr -d ' ') 行）"
nd2="$(jq -r '(.auto_fix.repos[0].decisions // []) | length' "${T}/st2.json" 2>/dev/null)"
[ "${nd2}" = "0" ] || ng "st2.json の .auto_fix.repos[0].decisions が空でない（${nd2:-不明} 件: $(jq -c '.auto_fix.repos[0].decisions' "${T}/st2.json" 2>/dev/null | head -c 300)）"

# 期待 3: dev に fixed2.txt
git ls-tree -r --name-only dev 2>/dev/null | grep -qxF 'fixed2.txt' || ng "git ls-tree -r --name-only dev に fixed2.txt が無い"

# 期待 4: owner_decision の通知はちょうど 1 つ
nf=".kantoku/notifications.jsonl"
no=0
if [ -f "${nf}" ]; then
  no="$(jq -R -r 'fromjson? | select(.data.reason? == "owner_decision") | "x"' "${nf}" 2>/dev/null | wc -l | tr -d ' ')"
fi
[ "${no}" = "1" ] || ng ".kantoku/notifications.jsonl の data.reason が owner_decision の行がちょうど 1 つでない（${no} 行）"

# 期待 5: stuck で「今回足した・変えた…」を含む発見に s2-c3 が無い
bad=""
for f in daihon/state/findings/*.json; do
  [ -f "${f}" ] || continue
  hit="$(jq -r 'select(.kind == "stuck") | ((.summary // "") + "\n" + (.detail // ""))' "${f}" 2>/dev/null)"
  [ -n "${hit}" ] || continue
  printf '%s' "${hit}" | grep -qF '今回足した・変えたチェックのうち着手前から通っていたもの' || continue
  if printf '%s' "${hit}" | grep -qF 's2-c3'; then
    bad="${bad} ${f##*/}"
  fi
done
[ -z "${bad}" ] || ng "「今回足した・変えたチェックのうち着手前から通っていたもの」を含む stuck の発見に s2-c3 がある:${bad}"

if [ "${fail}" -eq 0 ]; then
  echo "OK: 1 回目のあと s2-c3 は passed、2 回目は判断待ちにならず merged で dev に fixed2.txt、owner_decision の通知は 1 つ、締めの一覧の発見に s2-c3 は無い"
fi
exit "${fail}"
