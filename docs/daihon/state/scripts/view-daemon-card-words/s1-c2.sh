#!/usr/bin/env bash
# daihon-check: view-daemon-card-words/s1-c2
# def-hash: sha256:7330b34d58d4f2ee078c61217790efc8fed5d4df03f581ec141da6b76e8462e0
# 準備 C（Daihon/examples/v2 の写しに、デーモンの判断待ちの発見と目印の無い詰まりの発見を置く）をして、
# 写しで daihon view --out "$D/out.html" を実行し、2 つの発見のカードの中身を読む。
# 判断待ちのカード: 「デーモンの判断待ち：」「dev に入れる」があり、「決めてほしいこと」の行に「デーモン」があり、
#   「詰まりの知らせ」「Sakka と相談する」が無い。目印の無い詰まりのカード: 「詰まりの知らせ：」「Sakka と決めます」がある
set -u

ROOT="$(pwd)"
command -v perl >/dev/null 2>&1 || { echo "perl が無いので確かめられない"; exit 77; }
export PATH="${ROOT}/.tools/bin:${PATH}"
command -v daihon >/dev/null 2>&1 || { echo "daihon が見つからないので確かめられない"; exit 77; }
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無いので確かめられない"; exit 77; }

D="$(mktemp -d)"
cleanup() {
  cd / || true
  rm -rf "${D}"
}
trap cleanup EXIT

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
if ! daihon view --out "${D}/out.html" > "${D}/view.txt" 2>&1; then
  echo "NG: daihon view --out が失敗した: $(head -c 300 "${D}/view.txt" | tr '\n' ' ')"
  exit 1
fi
[ -s "${D}/out.html" ] || { echo "NG: daihon view --out の出力 out.html が空か無い"; exit 1; }

# id を含むカード（<div class="task" …> から、それと対になる </div> まで）を抜き出す
card() {
  perl -e '
    my ($file, $id) = @ARGV;
    open(my $fh, "<", $file) or exit 2;
    local $/; my $html = <$fh>; close $fh;
    while ($html =~ /<div class="task"[\s>]/g) {
      my $start = $-[0];
      pos($html) = $start + 4;
      my $depth = 1; my $end = -1;
      while ($html =~ /<(\/?)div\b[^>]*>/g) {
        if ($1 eq "/") { $depth--; } else { $depth++; }
        if ($depth == 0) { $end = pos($html); last; }
      }
      last if $end < 0;
      my $c = substr($html, $start, $end - $start);
      if (index($c, $id) >= 0) { print $c; exit 0; }
      pos($html) = $end;
    }
    exit 1;
  ' "$1" "$2"
}

fail=0
ng() { echo "NG: $*"; fail=1; }

C1="${D}/card1.html"
C2="${D}/card2.html"
card "${D}/out.html" "f-20261211-session-handoff-stuck-1" > "${C1}" || ng "f-20261211-session-handoff-stuck-1 を含むカードが無い"
card "${D}/out.html" "f-20261211-session-start-stuck-1" > "${C2}" || ng "f-20261211-session-start-stuck-1 を含むカードが無い"

if [ -s "${C1}" ]; then
  grep -qF 'デーモンの判断待ち：' "${C1}" || ng "判断待ちのカードに「デーモンの判断待ち：」が無い"
  grep -qF 'dev に入れる' "${C1}" || ng "判断待ちのカードに「dev に入れる」が無い"
  if ! grep -F '決めてほしいこと' "${C1}" | grep -qF 'デーモン'; then
    ng "判断待ちのカードの「決めてほしいこと」を含む行に「デーモン」が無い: $(grep -F '決めてほしいこと' "${C1}" | head -n 1 | head -c 300)"
  fi
  grep -qF '詰まりの知らせ' "${C1}" && ng "判断待ちのカードに「詰まりの知らせ」がある"
  grep -qF 'Sakka と相談する' "${C1}" && ng "判断待ちのカードに「Sakka と相談する」がある"
fi

if [ -s "${C2}" ]; then
  grep -qF '詰まりの知らせ：' "${C2}" || ng "目印の無い詰まりのカードに「詰まりの知らせ：」が無い"
  grep -qF 'Sakka と決めます' "${C2}" || ng "目印の無い詰まりのカードに「Sakka と決めます」が無い"
fi

[ "${fail}" = "0" ] || exit 1
exit 0
