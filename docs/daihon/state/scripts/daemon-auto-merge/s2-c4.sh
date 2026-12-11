#!/usr/bin/env bash
# daihon-check: daemon-auto-merge/s2-c4
# def-hash: sha256:a71a5082aa7277f731ab2e19536111fbd656ca66eef82e539e2acebb6c638dc3
# s2-c3 と同じ準備（.daihon.toml の doc_edits = false を含む、準備 H つき）と流れで、判断待ちのカードの「修正ループの順番待ちに戻す」を送り（ポート 18813）、
# デーモンがそのシナリオをまた回して、新しいブランチ auto-fix/session-handoff-2 で判断待ちを置き直すことを確かめる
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
PORT=18813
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

# 準備 B（準備 A の git init を -b dev にし、commit の前に user を設定する）。commit の前に notes.md を足す。.daihon.toml に [auto_merge] doc_edits = false を足す
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
printf '%s\n' '# notes' > "${T}/w/notes.md"
# 文書だけの直しを今までどおり判断待ちにする（daemon-merge-doc-edits）
printf '%s\n' '[auto_merge]' 'doc_edits = false' >> "${T}/w/.daihon.toml"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
# 準備 H（fix-verdict-all-auto の s2-c1）: 写しの session-handoff から s1-c1 を除く（commit の前に）
H="${T}/h"; mkdir -p "${H}"
awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${H}/sh.md" && cp "${H}/sh.md" daihon/scenarios/session-handoff.md && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json && rm -f daihon/state/scripts/session-handoff/s1-c1.sh || { echo "NG: 準備 H ができない"; exit 1; }
rm -rf "${H}"
git init -q -b dev && git config user.name t && git config user.email t@example.invalid \
  && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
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

# decisions の長さが 1 になるまで最大 60 秒待つ
i=0
while [ "${i}" -lt 60 ]; do
  n="$(kantoku daemon status --json 2>/dev/null | jq -r '(.auto_fix.repos[0].decisions // []) | length' 2>/dev/null)"
  [ "${n}" = "1" ] && break
  sleep 1
  i=$((i + 1))
done
sleep 3
kantoku daemon status --json > "${T}/st.json" 2>/dev/null

F="$(jq -r '.auto_fix.repos[0].decisions[0].finding // empty' "${T}/st.json" 2>/dev/null)"
if [ -z "${F}" ]; then
  echo "NG: 判断待ちが置かれない（.auto_fix.repos[0].decisions[0].finding が無い）"
  exit 1
fi

# デーモンは止めずに、$T/w で daihon view --serve を起動し、ページを取る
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

# ページに埋め込まれた合言葉
token="$(perl -ne 'if (/<body\b[^>]*\bdata-token="([^"]*)"/) { print $1; exit 0 }' "${T}/page.html")"
[ -n "${token}" ] || { echo "NG: page.html に合言葉（<body data-token>）が埋め込まれていない"; exit 1; }

# 判断待ちのカードの「修正ループの順番待ちに戻す」のボタンの data-* を取り出す（1 行に 1 つ、名前<TAB>値）
FID="${F}" perl -0ne '
  sub unesc { my $s = shift; $s =~ s/&quot;/"/g; $s =~ s/&#39;/\x27/g; $s =~ s/&lt;/</g; $s =~ s/&gt;/>/g; $s =~ s/&amp;/&/g; return $s; }
  my $id = $ENV{FID};
  while (/<button\b([^>]*)>/sg) {
    my $attr = $1;
    next unless $attr =~ /data-do="choose"/;
    next unless index($attr, "data-finding=\"$id\"") >= 0;
    next unless $attr =~ /data-choice="修正ループの順番待ちに戻す"/;
    while ($attr =~ /\bdata-([a-z0-9_-]+)="([^"]*)"/g) { print "$1\t" . unesc($2) . "\n"; }
    exit 0;
  }
' "${T}/page.html" > "${T}/button.txt"
if [ ! -s "${T}/button.txt" ]; then
  echo "NG: ページに、判断待ちの発見（${F}）のカードの「修正ループの順番待ちに戻す」のボタンが無い"
  exit 1
fi

# ボタンと同じ中身（data-* と合言葉）を /record へ送る
set -- --data-urlencode "token=${token}"
while IFS="$(printf '\t')" read -r k v; do
  set -- "$@" --data-urlencode "${k}=${v}"
done < "${T}/button.txt"
code="$(curl -s --max-time 5 -o "${T}/post.json" -w '%{http_code}' -X POST "$@" "http://127.0.0.1:${PORT}/record")"

# サーバに kill -INT を送る
kill -INT "${SERVER_PID}" 2>/dev/null
for _ in $(seq 1 50); do
  kill -0 "${SERVER_PID}" 2>/dev/null || break
  sleep 0.1
done
if ! kill -0 "${SERVER_PID}" 2>/dev/null; then
  wait "${SERVER_PID}" 2>/dev/null
  SERVER_PID=""
fi

# $T/calls が 2 行になるまで最大 30 秒待つ
i=0
while [ "${i}" -lt 30 ]; do
  nc="$(wc -l < "${T}/calls" 2>/dev/null | tr -d ' ')"
  [ "${nc:-0}" -ge 2 ] 2>/dev/null && break
  sleep 1
  i=$((i + 1))
done
# decisions の長さがまた 1 になるまで最大 60 秒待つ
i=0
while [ "${i}" -lt 60 ]; do
  n="$(kantoku daemon status --json 2>/dev/null | jq -r '(.auto_fix.repos[0].decisions // []) | length' 2>/dev/null)"
  [ "${n}" = "1" ] && break
  sleep 1
  i=$((i + 1))
done
kantoku daemon status --json > "${T}/st2.json" 2>/dev/null
kantoku daemon stop >/dev/null 2>&1

fail=0
ng() { echo "NG: $*"; fail=1; }

case "${code}" in
  2*) : ;;
  *) echo "（参考）送った「修正ループの順番待ちに戻す」の番号: ${code}: $(head -c 300 "${T}/post.json" | tr '\n' ' ')" ;;
esac

nc="$(wc -l < "${T}/calls" 2>/dev/null | tr -d ' ')"
[ "${nc}" = "2" ] || ng "\$T/calls が 2 行でない（${nc:-0} 行）"

nl="$(git log --oneline dev 2>/dev/null | wc -l | tr -d ' ')"
[ "${nl}" = "1" ] || ng "git log --oneline dev | wc -l が 1 でない（${nl:-0}）"

git rev-parse --verify -q auto-fix/session-handoff >/dev/null 2>&1 || ng "auto-fix/session-handoff のブランチが無い"
git rev-parse --verify -q auto-fix/session-handoff-2 >/dev/null 2>&1 || ng "auto-fix/session-handoff-2 のブランチが無い"

sel='[.auto_fix.repos[0].scenarios[]? | select(.scenario == "session-handoff")][0]'
f="$(jq -r "${sel} | if . == null then empty else (.failures | tostring) end" "${T}/st2.json" 2>/dev/null)"
[ "${f}" = "0" ] || ng "st2.json で session-handoff の failures が 0 でない（${f:-なし}）"
st="$(jq -r "${sel} | if . == null then empty else (.stopped | tostring) end" "${T}/st2.json" 2>/dev/null)"
[ "${st}" = "false" ] || ng "st2.json で session-handoff の stopped が false でない（${st:-なし}）"

exit "${fail}"
