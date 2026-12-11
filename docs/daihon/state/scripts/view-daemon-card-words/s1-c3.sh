#!/usr/bin/env bash
# daihon-check: view-daemon-card-words/s1-c3
# def-hash: sha256:6392bdebc27663598271cd0bce2951d1c0e46a2d1303e536c5cf3bfe483554d0
# 準備 C（Daihon/examples/v2 の写しに、デーモンの判断待ちの発見と目印の無い詰まりの発見を置く）をして、
# daihon view --serve --port 18822 でページを取り、判断待ちのカードの「dev に入れる」を
# ページに埋め込まれた合言葉つきで curl で /record に送り、サーバに kill -INT を送る。
# 2 で始まる番号が返り、from が human の発見がちょうど 1 つで、choice と answers が期待どおりかを確かめる
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}"

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "エージェントの目印（DAIHON_AGENT）がある環境では、ページのボタンからの記録をサーバが断るので確かめられない"
  exit 77
fi
for c in curl perl jq daihon; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が見つからないので確かめられない"; exit 77; }
done
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無いので確かめられない"; exit 77; }
PORT=18822
if curl -s --max-time 2 -o /dev/null "http://127.0.0.1:${PORT}/" 2>/dev/null; then
  echo "ポート ${PORT} をすでにほかのプロセスが使っている"
  exit 77
fi

D="$(mktemp -d)"
SERVER_PID=""
cleanup() {
  if [ -n "${SERVER_PID}" ] && kill -0 "${SERVER_PID}" 2>/dev/null; then
    kill -KILL "${SERVER_PID}" 2>/dev/null
    wait "${SERVER_PID}" 2>/dev/null
  fi
  cd / || true
  rm -rf "${D}"
}
trap cleanup EXIT
trap 'exit 1' INT TERM

# 準備 C
cp -R "${ROOT}/Daihon/examples/v2" "${D}/a" || { echo "NG: 見本を写せない"; exit 1; }
FD="${D}/a/daihon/state/findings"
mkdir -p "${FD}"
cat > "${FD}/f-20261211-session-handoff-stuck-1.json" <<'EOF'
{"daihon":2,"id":"f-20261211-session-handoff-stuck-1","at":"2026-12-11T09:00:00+09:00","from":"watcher","kind":"stuck","scenario":"session-handoff","summary":"判断待ち: session-handoff の直しは判定が「merge してよい」でしたが、締めの一覧に notes.md が出たので dev に入れていません。直しはブランチ auto-fix/session-handoff に残っています","choices":[{"label":"dev に入れる","hint":"残したブランチを dev に入れる"},{"label":"修正ループの順番待ちに戻す","hint":"入れずに、また回す対象に戻す"},{"label":"このシナリオを止める","hint":"入れずに、このシナリオを回さない"}],"kantoku_auto_fix_decision":{"scenario":"session-handoff","branch":"auto-fix/session-handoff"}}
EOF
cat > "${FD}/f-20261211-session-start-stuck-1.json" <<'EOF'
{"daihon":2,"id":"f-20261211-session-start-stuck-1","at":"2026-12-11T09:00:00+09:00","from":"watcher","kind":"stuck","scenario":"session-start","summary":"見本の詰まり"}
EOF

FID="f-20261211-session-handoff-stuck-1"
CHOICE="dev に入れる"

cd "${D}/a" || { echo "NG: 写しに入れない"; exit 1; }
daihon view --serve --port "${PORT}" > "${D}/serve.txt" 2>&1 &
SERVER_PID=$!
ready=0
for _ in $(seq 1 100); do
  if curl -s --max-time 1 -o /dev/null "http://127.0.0.1:${PORT}/" 2>/dev/null; then ready=1; break; fi
  kill -0 "${SERVER_PID}" 2>/dev/null || break
  sleep 0.1
done
if [ "${ready}" != "1" ]; then
  echo "NG: daihon view --serve が待ち受けない: $(head -c 300 "${D}/serve.txt" | tr '\n' ' ')"
  exit 1
fi
curl -s --max-time 5 "http://127.0.0.1:${PORT}/" > "${D}/page.html"
[ -s "${D}/page.html" ] || { echo "NG: curl でページが取れない（page.html が空）"; exit 1; }

# ページに埋め込まれた合言葉
token="$(perl -ne 'if (/<body\b[^>]*\bdata-token="([^"]*)"/) { print $1; exit 0 }' "${D}/page.html")"
[ -n "${token}" ] || { echo "NG: ページに合言葉（<body data-token>）が埋め込まれていない"; exit 1; }

# 判断待ちのカードの「dev に入れる」のボタンの data-* を取り出す（1 行に 1 つ、名前<TAB>値）
FID="${FID}" CHOICE="${CHOICE}" perl -0ne '
  sub unesc { my $s = shift; $s =~ s/&quot;/"/g; $s =~ s/&#39;/\x27/g; $s =~ s/&lt;/</g; $s =~ s/&gt;/>/g; $s =~ s/&amp;/&/g; return $s; }
  my $id = $ENV{FID};
  my $ch = $ENV{CHOICE};
  while (/<button\b([^>]*)>/sg) {
    my $attr = $1;
    next unless $attr =~ /data-do="choose"/;
    next unless index($attr, "data-finding=\"$id\"") >= 0;
    next unless index($attr, "data-choice=\"$ch\"") >= 0;
    while ($attr =~ /\bdata-([a-z0-9_-]+)="([^"]*)"/g) { print "$1\t" . unesc($2) . "\n"; }
    exit 0;
  }
' "${D}/page.html" > "${D}/button.txt"
if [ ! -s "${D}/button.txt" ]; then
  echo "NG: ページに、判断待ちの発見（${FID}）のカードの「${CHOICE}」のボタンが無い"
  exit 1
fi

# ボタンと同じ中身（data-* と合言葉）を /record へ送る
set -- --data-urlencode "token=${token}"
while IFS="$(printf '\t')" read -r k v; do
  set -- "$@" --data-urlencode "${k}=${v}"
done < "${D}/button.txt"
code="$(curl -s --max-time 5 -o "${D}/post.json" -w '%{http_code}' -X POST "$@" "http://127.0.0.1:${PORT}/record")"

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

fail=0
ng() { echo "NG: $*"; fail=1; }

# 2 で始まる番号が返る
case "${code}" in
  2*) : ;;
  *) ng "送った「${CHOICE}」に 2 で始まる番号が返らない（${code}: $(head -c 300 "${D}/post.json" | tr '\n' ' ')）" ;;
esac

# from が human の発見がちょうど 1 つあり、choice と answers が期待どおり
humans=0
good=0
for f in daihon/state/findings/*.json; do
  [ -f "${f}" ] || continue
  jq -e '.from == "human"' "${f}" >/dev/null 2>&1 || continue
  humans=$((humans + 1))
  if jq -e --arg c "${CHOICE}" --arg id "${FID}" \
    '.choice == $c and (.answers == $id or ((.answers | type) == "array" and .answers == [$id]))' \
    "${f}" >/dev/null 2>&1; then
    good=$((good + 1))
  else
    got="$(jq -c '{choice, answers}' "${f}" 2>/dev/null)"
  fi
done
if [ "${humans}" != "1" ]; then
  ng "daihon/state/findings/ に from が human の発見がちょうど 1 つではない（${humans} 個）"
elif [ "${good}" != "1" ]; then
  ng "from が human の発見の choice が「${CHOICE}」、answers が ${FID} になっていない（${got:-}）"
fi

[ "${fail}" = "0" ] || exit 1
echo "OK: ${code} が返り、from が human の発見がちょうど 1 つで、choice が「${CHOICE}」、answers が ${FID}"
exit 0
