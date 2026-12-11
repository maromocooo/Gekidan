#!/usr/bin/env bash
# daihon-check: view-daemon-card-words/s1-c1
# def-hash: sha256:9dbf9f23b6f40e1c2228dd87f2a9414ba0d94364c76924a645a865df7bd19b0f
# 準備 C（Daihon/examples/v2 の写しに、デーモンの判断待ちの発見と目印の無い詰まりの発見を置く）をして、
# daihon view --serve --port 18821 でページを取り、kill -INT で止める。
# 判断待ちのカードの言葉・ボタンと、目印の無い詰まりのカードの言葉・ボタンと、サーバが 5 秒以内に終わることを確かめる
set -u

ROOT="$(pwd)"
for c in curl perl; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が無いので確かめられない"; exit 77; }
done
export PATH="${ROOT}/.tools/bin:${PATH}"
command -v daihon >/dev/null 2>&1 || { echo "daihon が見つからないので確かめられない"; exit 77; }
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無いので確かめられない"; exit 77; }
PORT=18821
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

if [ ! -s "${D}/page.html" ]; then
  ng "curl でページが取れない（page.html が空）"
  exit 1
fi

# 「あなたがやること」の欄をカードに分け、2 つの発見のカードを調べる
res="$(perl -0ne '
  my ($todo) = /(<section class="todo.*?<\/section>)/s;
  if (!defined $todo || index($todo, "あなたがやること") < 0) { print "NOTODO\n"; exit 0; }
  my @cards = grep { /^<div class="task"/ } split(/(?=<div class="task"[\s>])/, $todo);
  sub has_button {
    my ($c, $label) = @_;
    while ($c =~ /<button\b([^>]*)>(.*?)<\/button>/sg) {
      my ($a, $body) = ($1, $2);
      return 1 if index($a, "data-choice=\"$label\"") >= 0 || index($body, ">$label<") >= 0;
    }
    return 0;
  }
  my ($c1) = grep { index($_, "f-20261211-session-handoff-stuck-1") >= 0 } @cards;
  my ($c2) = grep { index($_, "f-20261211-session-start-stuck-1") >= 0 } @cards;
  if (!defined $c1) { print "NG\tf-20261211-session-handoff-stuck-1 を含むカードが無い\n"; }
  else {
    for my $w ("デーモンの判断待ち：", "session-handoff", "auto-fix/session-handoff") {
      print "NG\t判断待ちのカードに「${w}」が無い\n" if index($c1, $w) < 0;
    }
    for my $l ("dev に入れる", "修正ループの順番待ちに戻す", "このシナリオを止める") {
      print "NG\t判断待ちのカードに「${l}」のボタンが無い\n" unless has_button($c1, $l);
    }
    for my $w ("詰まりの知らせ", "次の Sakka の回が台本に書きます", "Sakka と相談する") {
      print "NG\t判断待ちのカードに「${w}」がある\n" if index($c1, $w) >= 0;
    }
  }
  if (!defined $c2) { print "NG\tf-20261211-session-start-stuck-1 を含むカードが無い\n"; }
  else {
    for my $w ("詰まりの知らせ：", "Sakka と相談する") {
      print "NG\t目印の無い詰まりのカードに「${w}」が無い\n" if index($c2, $w) < 0;
    }
  }
  print "DONE\n";
' "${D}/page.html")"

case "${res}" in
  *NOTODO*) ng "page.html に「あなたがやること」の欄が無い" ;;
  *DONE*) : ;;
  *) ng "page.html を読めない（${res}）" ;;
esac
msgs=""
while IFS= read -r line; do
  case "${line}" in
    "NG	"*) msgs="${msgs:+${msgs}。}${line#NG	}" ;;
  esac
done <<EOF
${res}
EOF
[ -z "${msgs}" ] || ng "${msgs}"

exit "${fail}"
