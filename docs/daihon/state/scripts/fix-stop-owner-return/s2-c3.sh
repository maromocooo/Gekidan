#!/usr/bin/env bash
# daihon-check: fix-stop-owner-return/s2-c3
# def-hash: sha256:0cef99e0fdbd5f7580ec9d6d8ef53962b143a94e47bcbc4b7ecac57148e77a77
# s2-c2 と同じ準備（オーナーの判断待ちにして、ページの「修正ループの順番待ちに戻す」を押す）をしてから、
# 同じフォルダで kantoku fix --queue と KANTOKU_WORKER=none kantoku fix --dry-run（--scenario なし）を実行し、新しいタスクを読む。
# --queue に session-handoff と戻った理由（オーナーがページで戻したこと・発見の id）が出て、
# --dry-run が順番待ちから session-handoff を選び、タスクにオーナーがページで戻したことが書いてあるのを確かめる
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}"

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "エージェントの目印（DAIHON_AGENT）がある環境では、準備のページのボタンからの記録をサーバが断るので確かめられない"
  exit 77
fi
for c in kantoku daihon jq git curl perl; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が見つからない"; exit 77; }
done
PORT=18797
if curl -s --max-time 2 -o /dev/null "http://127.0.0.1:${PORT}/" 2>/dev/null; then
  echo "ポート ${PORT} をすでにほかのプロセスが使っている"; exit 77
fi
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い"; exit 77; }

mkdir -p "${ROOT}/.tmp"
d="$(mktemp -d "${ROOT}/.tmp/fsor-s2c3.XXXXXX")"
SERVER_PID=""
stop_server() {
  if [ -n "${SERVER_PID}" ] && kill -0 "${SERVER_PID}" 2>/dev/null; then
    kill -INT "${SERVER_PID}" 2>/dev/null
    for _ in $(seq 1 50); do
      kill -0 "${SERVER_PID}" 2>/dev/null || break
      sleep 0.1
    done
    kill -KILL "${SERVER_PID}" 2>/dev/null
    wait "${SERVER_PID}" 2>/dev/null
  fi
  SERVER_PID=""
}
cleanup() {
  stop_server
  rm -rf "${d}"
}
trap cleanup EXIT
trap 'exit 1' INT TERM

T="${d}/tools"
W="${d}/try"
mkdir -p "${T}"

# 偽の開発役（s1-c1 と同じ）
cat > "${T}/worker.sh" <<'EOF'
#!/bin/sh
T="$(cd "$(dirname "$0")" && pwd)"
echo call >> "${T}/calls"
c="${FAKE_CHECK:-s2-c1}"
if [ "${c}" = none ]; then
  echo "KANTOKU_SUMMARY: s2-c1 の期待が試験台の sample-cli と食い違う"
  echo "KANTOKU_CAUSE: 台本"
else
  echo "KANTOKU_SUMMARY: ${c} の期待が試験台の sample-cli と食い違う"
  echo "KANTOKU_CAUSE: 台本（食い違うチェック: ${c}）"
fi
EOF

cp -R "${ROOT}/Daihon/examples/v2" "${W}" || { echo "NG: 試験台を写せない"; exit 1; }
cd "${W}" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: git の準備に失敗"; exit 1; }

SP="${ROOT}/Daihon/examples/sample-project"

# 準備 1: 1 回目の修正ループを止め、[declined] を足す
PATH="${SP}:${PATH}" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 3 --worker "cmd:sh ${T}/worker.sh" > "${d}/out1.txt" 2>&1
id="$(jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | .id' daihon/state/findings/*.json 2>/dev/null)"
if [ -z "${id}" ] || [ "$(printf '%s\n' "${id}" | wc -l | tr -d ' ')" != "1" ]; then
  echo "NG: 準備の 1 回目の修正ループで session-handoff の詰まりの発見が 1 件置かれない（${id}）"
  exit 1
fi
printf -- '- \x60%s\x60 [declined]: 台本の側ではない。s2-c1 の期待どおりに handoff を作れば通る\n' "${id}" >> daihon/triage.md

# 準備 2: 同じ食い違い（s2-c1）で 2 回目を回し、オーナーの判断待ちにする
PATH="${SP}:${PATH}" kantoku fix --root . --yes --no-model --max-retries 3 --worker "cmd:sh ${T}/worker.sh" > "${d}/out2.txt" 2>&1
stuck_id="$(jq -s -r '[.[] | select(.kind == "stuck" and .scenario == "session-handoff")] | sort_by(.at) | last | .id // ""' daihon/state/findings/*.json 2>/dev/null)"
if [ -z "${stuck_id}" ] || [ "${stuck_id}" = "${id}" ]; then
  echo "NG: 準備の 2 回目の修正ループで新しい詰まりの発見が置かれない"
  exit 1
fi
grep -q 'オーナーの判断' "${d}/out2.txt" || { echo "NG: 準備の 2 回目の kantoku fix で、オーナーの判断待ちにならない"; exit 1; }

ls daihon/state/findings/ 2>/dev/null | LC_ALL=C sort > "${d}/findings-before.txt"

# 準備 3: ページの判断のカードの「修正ループの順番待ちに戻す」を押す
daihon view --serve --port "${PORT}" > "${d}/serve.txt" 2>&1 &
SERVER_PID=$!
ready=0
for _ in $(seq 1 100); do
  if curl -s --max-time 1 -o /dev/null "http://127.0.0.1:${PORT}/" 2>/dev/null; then ready=1; break; fi
  kill -0 "${SERVER_PID}" 2>/dev/null || break
  sleep 0.1
done
[ "${ready}" = "1" ] || { echo "NG: 準備の daihon view --serve が待ち受けない: $(head -c 300 "${d}/serve.txt" | tr '\n' ' ')"; exit 1; }
curl -s --max-time 5 "http://127.0.0.1:${PORT}/" > "${d}/page.html"
token="$(perl -ne 'if (/<body\b[^>]*\bdata-token="([^"]*)"/) { print $1; exit 0 }' "${d}/page.html")"
[ -n "${token}" ] || { echo "NG: 準備のページに合言葉（<body data-token>）が無い"; exit 1; }
FID="${stuck_id}" perl -0ne '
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
' "${d}/page.html" > "${d}/button.txt"
[ -s "${d}/button.txt" ] || { echo "NG: 準備のページに、${stuck_id} のカードの「修正ループの順番待ちに戻す」のボタンが無い"; exit 1; }
set -- --data-urlencode "token=${token}"
while IFS="$(printf '\t')" read -r k v; do
  set -- "$@" --data-urlencode "${k}=${v}"
done < "${d}/button.txt"
code="$(curl -s --max-time 5 -o "${d}/post.json" -w '%{http_code}' -X POST "$@" "http://127.0.0.1:${PORT}/record")"
stop_server
case "${code}" in
  2*) : ;;
  *) echo "NG: 準備の「修正ループの順番待ちに戻す」の送信に 2 で始まる番号が返らない（${code}）"; exit 1 ;;
esac

# ページで置かれた発見（from: human）の id
human_id=""
for f in daihon/state/findings/*.json; do
  [ -f "${f}" ] || continue
  grep -qxF "$(basename "${f}")" "${d}/findings-before.txt" && continue
  if jq -e '.from == "human"' "${f}" >/dev/null 2>&1; then
    human_id="$(jq -r '.id // ""' "${f}")"
  fi
done
[ -n "${human_id}" ] || { echo "NG: 準備で、ページから from: human の発見が置かれない"; exit 1; }

fail=0
ng() { echo "NG: $1"; fail=1; }

# このチェックの操作
kantoku fix --root . --queue > "${d}/queue.txt" 2>&1
KANTOKU_WORKER=none kantoku fix --root . --dry-run > "${d}/dry.txt" 2>&1
task="$(ls -t .kantoku/tasks/*-session-handoff.md 2>/dev/null | head -n 1)"

# --queue に session-handoff が出て、戻った理由（オーナーがページで順番待ちに戻したこと・発見の id）が出る
grep -q 'session-handoff' "${d}/queue.txt" || ng "kantoku fix --queue に session-handoff が出ない"
reason="$(grep '戻った理由' "${d}/queue.txt")"
if [ -z "${reason}" ]; then
  ng "kantoku fix --queue に戻った理由が出ない"
else
  printf '%s\n' "${reason}" | grep -q 'オーナー' && printf '%s\n' "${reason}" | grep -q 'ページ' && printf '%s\n' "${reason}" | grep -q '順番待ちに戻' \
    || ng "kantoku fix --queue の戻った理由に、オーナーがページで順番待ちに戻したことが出ない: $(printf '%s\n' "${reason}" | head -n 1 | cut -c1-200)"
  printf '%s\n' "${reason}" | grep -qF -e "${human_id}" -e "${stuck_id}" \
    || ng "kantoku fix --queue の戻った理由に、発見の id（${human_id} か ${stuck_id}）が出ない"
fi

# kantoku fix が順番待ちから session-handoff を選んだと出る
grep -Eq '順番待ちから session-handoff を選' "${d}/dry.txt" \
  || ng "kantoku fix --dry-run に、順番待ちから session-handoff を選んだと出ない: $(head -n 2 "${d}/dry.txt" | tr '\n' ' ' | cut -c1-200)"

# タスクに、オーナーがページで順番待ちに戻したことが書いてある
if [ -z "${task}" ] || [ ! -f "${task}" ]; then
  ng ".kantoku/tasks/ に session-handoff のタスクが無い"
else
  grep -Eq 'オーナーがページで(修正ループの)?順番待ちに戻' "${task}" \
    || ng "新しいタスク（${task}）に、オーナーがページで順番待ちに戻したことが書いていない"
fi

[ "${fail}" = "0" ] || exit 1
echo "OK: --queue に session-handoff と戻った理由（${human_id}）が出て、--dry-run が順番待ちから選び、タスクにオーナーがページで戻したことがある"
exit 0
