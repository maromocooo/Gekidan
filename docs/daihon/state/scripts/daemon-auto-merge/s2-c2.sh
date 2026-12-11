#!/usr/bin/env bash
# daihon-check: daemon-auto-merge/s2-c2
# def-hash: sha256:134987838160290b84015c3c9f9c61ca354f2a7b2b0faa225c50ccb307478dba
# s2-c1 と同じ準備（.daihon.toml の doc_edits = false を含む）と流れで判断待ちを置かせてデーモンを止めてから、daihon view --serve --port 18811 でページを取り、
# 「あなたがやること」の判断に、判断待ちの発見 F と session-handoff を含むカードがあり、3 つのボタンが並ぶこと、
# kill -INT のあとサーバが 5 秒以内に終わることを確かめる
set -u

ROOT="$(pwd)"
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "エージェントの目印（DAIHON_AGENT）がある環境では kantoku auto-fix --enable が断るので、判断待ちを置かせられず確かめられない"
  exit 77
fi
for c in jq curl perl git; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が無いので確かめられない"; exit 77; }
done
if [ ! -x "${ROOT}/.tools/bin/kantoku" ] || [ ! -x "${ROOT}/.tools/bin/daihon" ] || [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "kantoku・daihon か Daihon/examples/v2 が無いので確かめられない"
  exit 77
fi
PORT=18811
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

# 準備 B（準備 A の git init を -b dev にし、commit の前に user を設定する）。commit の前に notes.md を足し、.daihon.toml に [auto_merge] doc_edits = false を足す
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
kantoku daemon stop >/dev/null 2>&1

F="$(jq -r '.auto_fix.repos[0].decisions[0].finding // empty' "${T}/st.json" 2>/dev/null)"
if [ -z "${F}" ]; then
  echo "NG: 判断待ちが置かれない（.auto_fix.repos[0].decisions[0].finding が無い）"
  exit 1
fi

# $T/w で daihon view --serve を起動したまま、ページを取る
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

# サーバに kill -INT を送り、5 秒以内に終わるかを見る
kill -INT "${SERVER_PID}" 2>/dev/null
ended=0
for _ in $(seq 1 50); do
  if ! kill -0 "${SERVER_PID}" 2>/dev/null; then ended=1; break; fi
  sleep 0.1
done
if [ "${ended}" = "1" ]; then
  wait "${SERVER_PID}" 2>/dev/null
  SERVER_PID=""
fi

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${ended}" = "1" ] || ng "kill -INT を送ってから 5 秒たっても daihon view --serve が終わらない"

if [ ! -s "${T}/page.html" ]; then
  ng "curl でページが取れない（page.html が空）"
  exit 1
fi

# 「あなたがやること」の判断のカードのうち、$F と session-handoff を含むものを取り出し、3 つのボタンを探す
res="$(FID="${F}" perl -0ne '
  my $id = $ENV{FID};
  my ($todo) = /(<section class="todo.*?<\/section>)/s;
  if (!defined $todo) { print "NOTODO\n"; exit 0; }
  if (index($todo, "あなたがやること") < 0) { print "NOTODO\n"; exit 0; }
  my @cards = split(/(?=<div class="task">)/, $todo);
  my $found = 0;
  for my $c (@cards) {
    next unless $c =~ /^<div class="task">/;
    next unless $c =~ /k-decide/;
    next unless index($c, $id) >= 0 && index($c, "session-handoff") >= 0;
    $found = 1;
    my @miss;
    for my $label ("dev に入れる", "修正ループの順番待ちに戻す", "このシナリオを止める") {
      my $ok = 0;
      while ($c =~ /<button\b([^>]*)>(.*?)<\/button>/sg) {
        my ($a, $body) = ($1, $2);
        if (index($a, "data-choice=\"$label\"") >= 0 || index($body, ">$label<") >= 0) { $ok = 1; }
      }
      pos($c) = 0;
      push @miss, $label unless $ok;
    }
    print @miss ? "MISS\t" . join("・", @miss) . "\n" : "OK\n";
    exit 0;
  }
  print "NOCARD\n";
' "${T}/page.html")"

case "${res}" in
  OK) : ;;
  NOTODO) ng "page.html に「あなたがやること」の欄が無い" ;;
  NOCARD) ng "page.html の「あなたがやること」の判断に、${F} と session-handoff を含むカードが無い" ;;
  MISS*) ng "判断待ちのカード（${F}）にボタンが無い: $(printf '%s' "${res}" | cut -f2)" ;;
  *) ng "page.html を読めない（${res}）" ;;
esac

exit "${fail}"
