#!/usr/bin/env bash
# daihon-check: fix-stop-owner-return/s2-c1
# def-hash: sha256:7f1932b1fdaa88af1909dcc78c51e53e285505dcd5950119d52e59b56a644808
# s1-c3 と同じ準備（同じ食い違いの「台本」の報告で、オーナーの判断待ちになるまで）をしてから、
# daihon view --serve --port 18794 を起動したまま curl でページを取り、サーバに kill -INT を送る。
# 「あなたがやること」に 2 回目の修正ループで置かれた発見のカードがあり、「修正ループの順番待ちに戻す」の
# ボタンが選ぶとどうなるかの 1 行つきで並び、サーバが 5 秒以内に終わることを確かめる
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}"

command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない"; exit 77; }
command -v daihon >/dev/null 2>&1 || { echo "daihon が見つからない"; exit 77; }
command -v curl >/dev/null 2>&1 || { echo "curl が見つからない"; exit 77; }
command -v perl >/dev/null 2>&1 || { echo "perl が見つからない"; exit 77; }
PORT=18794
if curl -s --max-time 2 -o /dev/null "http://127.0.0.1:${PORT}/" 2>/dev/null; then
  echo "ポート ${PORT} をすでにほかのプロセスが使っている"; exit 77
fi
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い"; exit 77; }

mkdir -p "${ROOT}/.tmp"
d="$(mktemp -d "${ROOT}/.tmp/fsor-s2c1.XXXXXX")"
SERVER_PID=""
cleanup() {
  if [ -n "${SERVER_PID}" ] && kill -0 "${SERVER_PID}" 2>/dev/null; then
    kill -KILL "${SERVER_PID}" 2>/dev/null
    wait "${SERVER_PID}" 2>/dev/null
  fi
  rm -rf "${d}"
}
trap cleanup EXIT
trap 'exit 1' INT TERM

T="${d}/tools"
W="${d}/try"
mkdir -p "${T}"

# 偽の開発役（s1-c1 と同じ）: 呼ばれるたびに calls に 1 行足し、製品は変えず、原因が台本で食い違うチェックを書いた報告を出す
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

# 1 回目の修正ループを止める
PATH="${SP}:${PATH}" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 3 --worker "cmd:sh ${T}/worker.sh" > "${d}/out1.txt" 2>&1
id="$(jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | .id' daihon/state/findings/*.json 2>/dev/null)"
if [ -z "${id}" ] || [ "$(printf '%s\n' "${id}" | wc -l | tr -d ' ')" != "1" ]; then
  echo "NG: 1 回目の修正ループで session-handoff の詰まりの発見が 1 件置かれない（${id}）"
  exit 1
fi
printf -- '- \x60%s\x60 [declined]: 台本の側ではない。s2-c1 の期待どおりに handoff を作れば通る\n' "${id}" >> daihon/triage.md

# FAKE_CHECK を付けずに（前と同じ s2-c1）、--scenario なしで 2 回目を回す
PATH="${SP}:${PATH}" kantoku fix --root . --yes --no-model --max-retries 3 --worker "cmd:sh ${T}/worker.sh" > "${d}/out2.txt" 2>&1
out2="$(cat "${d}/out2.txt")"

fail=0
ng() { echo "NG: $1"; fail=1; }


newest_id="$(jq -s -r '[.[] | select(.kind == "stuck" and .scenario == "session-handoff")] | sort_by(.at) | last | .id // ""' daihon/state/findings/*.json 2>/dev/null)"
if [ -z "${newest_id}" ] || [ "${newest_id}" = "${id}" ]; then
  echo "NG: 2 回目の修正ループで新しい詰まりの発見が置かれない"
  exit 1
fi


# 準備はオーナーの判断待ちになるまで
printf '%s\n' "${out2}" | grep -q 'オーナーの判断' || { echo "NG: 準備の 2 回目の kantoku fix で、オーナーの判断待ちにならない"; exit 1; }

# このチェックの操作: サーバを起動したまま curl でページを取る
daihon view --serve --port "${PORT}" > "${d}/serve.txt" 2>&1 &
SERVER_PID=$!
ready=0
for _ in $(seq 1 100); do
  if curl -s --max-time 1 -o /dev/null "http://127.0.0.1:${PORT}/" 2>/dev/null; then ready=1; break; fi
  kill -0 "${SERVER_PID}" 2>/dev/null || break
  sleep 0.1
done
if [ "${ready}" != "1" ]; then
  echo "NG: daihon view --serve が待ち受けない: $(head -c 300 "${d}/serve.txt" | tr '\n' ' ')"
  exit 1
fi
curl -s --max-time 5 "http://127.0.0.1:${PORT}/" > page.html

# サーバに kill -INT を送り、5 秒以内に終わるかを見る
kill -INT "${SERVER_PID}" 2>/dev/null
stopped=0
for _ in $(seq 1 50); do
  if ! kill -0 "${SERVER_PID}" 2>/dev/null; then stopped=1; break; fi
  sleep 0.1
done
if [ "${stopped}" = "1" ]; then
  wait "${SERVER_PID}" 2>/dev/null
  SERVER_PID=""
else
  ng "kill -INT を送ってから 5 秒たってもサーバが終わらない"
fi

[ -s page.html ] || { echo "NG: curl でページが取れない（page.html が空）"; exit 1; }

# 「あなたがやること」の部分を取り出す
perl -0ne 'if (/(<section class="todo.*?<\/section>)/s) { print $1 }' page.html > "${d}/todo.html"
[ -s "${d}/todo.html" ] || { echo "NG: ページに「あなたがやること」が無い"; exit 1; }
grep -q 'あなたがやること' page.html || ng "ページに「あなたがやること」の見出しが無い"

grep -qF "data-finding=\"${newest_id}\"" "${d}/todo.html" || ng "「あなたがやること」に、2 回目の修正ループで置かれた発見（${newest_id}）のカードが無い"

# そのカードの「修正ループの順番待ちに戻す」のボタンと、選ぶとどうなるかの 1 行
FID="${newest_id}" perl -0ne '
  my $id = $ENV{FID};
  while (/<button\b([^>]*)>(.*?)<\/button>/sg) {
    my ($attr, $inner) = ($1, $2);
    next unless index($attr, "data-finding=\"$id\"") >= 0;
    next unless $attr =~ /data-pick="option"/;
    next unless $attr =~ /data-choice="修正ループの順番待ちに戻す"/;
    if ($inner =~ /class="choice-label"[^>]*>\s*修正ループの順番待ちに戻す\s*</ && $inner =~ /class="choice-hint"[^>]*>\s*([^<\s][^<]*)</) {
      print "BUTTON\t$1\n"; exit 0;
    }
    print "NOHINT\n"; exit 0;
  }
' "${d}/todo.html" > "${d}/button.txt"
case "$(head -n 1 "${d}/button.txt")" in
  BUTTON*) : ;;
  NOHINT) ng "発見（${newest_id}）のカードの「修正ループの順番待ちに戻す」のボタンに、選ぶとどうなるかの 1 行が無い" ;;
  *) ng "発見（${newest_id}）のカードに「修正ループの順番待ちに戻す」の選択肢のボタンが無い" ;;
esac

[ "${fail}" = "0" ] || exit 1
echo "OK: 「あなたがやること」に ${newest_id} のカードがあり、「修正ループの順番待ちに戻す」のボタンが 1 行つきで並び、サーバは 5 秒以内に終わった（$(cut -f2 "${d}/button.txt")）"
exit 0
