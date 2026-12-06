#!/usr/bin/env bash
# daihon-check: fix-stop-owner-return/s2-c2
# def-hash: sha256:6ce6651aaee21a373dddf9ab467eb35a1f45a92c0969ecf62b0bd4ff63df1327
# s1-c3 と同じ準備（同じ食い違いの「台本」の報告で、オーナーの判断待ちになるまで）をしてから、台本の中身の shasum を控え、
# daihon view --serve --port 18796 を起動したまま curl でページを取り、オーナーの判断待ちのカードの
# 「修正ループの順番待ちに戻す」を合言葉つきで curl で送り、ページを取り直してからサーバに kill -INT を送る。
# 2 で始まる番号が返り、from: human・選んだ選択肢の文・元の発見を指す発見が 1 件増え、中身の shasum は変わらず、
# 取り直したページの判断にそのカードが出ないことを確かめる
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}"

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "エージェントの目印（DAIHON_AGENT）がある環境では、ページのボタンからの記録をサーバが断るので確かめられない"
  exit 77
fi
command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない"; exit 77; }
command -v daihon >/dev/null 2>&1 || { echo "daihon が見つからない"; exit 77; }
command -v curl >/dev/null 2>&1 || { echo "curl が見つからない"; exit 77; }
command -v perl >/dev/null 2>&1 || { echo "perl が見つからない"; exit 77; }
command -v shasum >/dev/null 2>&1 || { echo "shasum が見つからない"; exit 77; }
PORT=18796
if curl -s --max-time 2 -o /dev/null "http://127.0.0.1:${PORT}/" 2>/dev/null; then
  echo "ポート ${PORT} をすでにほかのプロセスが使っている"; exit 77
fi
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い"; exit 77; }

mkdir -p "${ROOT}/.tmp"
d="$(mktemp -d "${ROOT}/.tmp/fsor-s2c2.XXXXXX")"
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

newest_id="$(jq -s -r '[.[] | select(.kind == "stuck" and .scenario == "session-handoff")] | sort_by(.at) | last | .id // ""' daihon/state/findings/*.json 2>/dev/null)"
if [ -z "${newest_id}" ] || [ "${newest_id}" = "${id}" ]; then
  echo "NG: 準備の 2 回目の修正ループで新しい詰まりの発見が置かれない"
  exit 1
fi
grep -q 'オーナーの判断' "${d}/out2.txt" || { echo "NG: 準備の 2 回目の kantoku fix で、オーナーの判断待ちにならない"; exit 1; }

fail=0
ng() { echo "NG: $1"; fail=1; }

# 中身の shasum を控える
content_sums() {
  ( cd daihon && find spec.md personas scenarios.md scenarios spikes triage.md -type f 2>/dev/null | LC_ALL=C sort | while IFS= read -r f; do shasum -a 256 "${f}"; done )
}
content_sums > "${d}/sums-before.txt"
[ -s "${d}/sums-before.txt" ] || { echo "NG: 台本の中身のファイルが見つからない"; exit 1; }

# 押す前の発見の一覧
ls daihon/state/findings/ 2>/dev/null | LC_ALL=C sort > "${d}/findings-before.txt"

# サーバを起動したまま curl でページを取る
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
[ -s page.html ] || { echo "NG: curl でページが取れない（page.html が空）"; exit 1; }

# page.html に埋め込まれた合言葉
token="$(perl -ne 'if (/<body\b[^>]*\bdata-token="([^"]*)"/) { print $1; exit 0 }' page.html)"
[ -n "${token}" ] || { echo "NG: page.html に合言葉（<body data-token>）が埋め込まれていない"; exit 1; }

# オーナーの判断待ちのカードの「修正ループの順番待ちに戻す」のボタンの data-* を取り出す（1 行に 1 つ、名前<TAB>値）
FID="${newest_id}" perl -0ne '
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
' page.html > "${d}/button.txt"
if [ ! -s "${d}/button.txt" ]; then
  echo "NG: ページに、オーナーの判断待ちの発見（${newest_id}）のカードの「修正ループの順番待ちに戻す」のボタンが無い"
  exit 1
fi

# ボタンと同じ中身（data-* と合言葉）を /record へ送る
set -- --data-urlencode "token=${token}"
while IFS="$(printf '\t')" read -r k v; do
  set -- "$@" --data-urlencode "${k}=${v}"
done < "${d}/button.txt"
code="$(curl -s --max-time 5 -o "${d}/post.json" -w '%{http_code}' -X POST "$@" "http://127.0.0.1:${PORT}/record")"

# ページを取り直す
curl -s --max-time 5 "http://127.0.0.1:${PORT}/" > page2.html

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

# 2 で始まる番号が返る
case "${code}" in
  2*) : ;;
  *) ng "送った「修正ループの順番待ちに戻す」に 2 で始まる番号が返らない（${code}: $(head -c 300 "${d}/post.json" | tr '\n' ' ')）" ;;
esac

# from: human・選んだ選択肢の文・オーナーの判断待ちの発見を指す発見が 1 件増える
choice="修正ループの順番待ちに戻す"
matched=0
for f in daihon/state/findings/*.json; do
  [ -f "${f}" ] || continue
  b="$(basename "${f}")"
  grep -qxF "${b}" "${d}/findings-before.txt" && continue
  if jq -e --arg c "${choice}" --arg id "${newest_id}" \
    '.from == "human" and ([.. | strings | select(contains($c))] | length > 0) and ([.. | strings | select(. == $id)] | length > 0)' \
    "${f}" >/dev/null 2>&1; then
    matched=$((matched + 1))
  fi
done
[ "${matched}" = "1" ] || ng "daihon/state/findings/ に、from が human で「${choice}」の文を持ち、${newest_id} を指す発見が 1 件増えない（${matched} 件）"

# 控えた中身の shasum は変わらない
content_sums > "${d}/sums-after.txt"
if ! cmp -s "${d}/sums-before.txt" "${d}/sums-after.txt"; then
  ng "台本の中身の shasum が変わった: $(diff "${d}/sums-before.txt" "${d}/sums-after.txt" | grep '^[<>]' | head -n 3 | tr '\n' ' ')"
fi

# 取り直したページの判断に、そのカードが出ない
[ -s page2.html ] || { echo "NG: 取り直したページが取れない（page2.html が空）"; exit 1; }
perl -0ne 'if (/(<section class="todo.*?<\/section>)/s) { print $1 }' page2.html > "${d}/todo2.html"
if [ -s "${d}/todo2.html" ]; then
  grep -qF "data-finding=\"${newest_id}\"" "${d}/todo2.html" && ng "取り直したページの「あなたがやること」に、まだ ${newest_id} のカードが出る"
else
  grep -qF "data-finding=\"${newest_id}\"" page2.html && ng "取り直したページに、まだ ${newest_id} のカードが出る"
fi

[ "${fail}" = "0" ] || exit 1
echo "OK: ${code} が返り、${newest_id} を指す from: human の発見が 1 件増え、中身は変わらず、取り直したページにそのカードは出ない"
exit 0
