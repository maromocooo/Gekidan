#!/usr/bin/env bash
# daihon-check: browser-view/s3-c10
# def-hash: sha256:a200c7f21791665c9be08de2fb999c09e9bc951f2a2a12efe88ca5573e762896
# 下ごしらえ（s1-c1 の見本の写しと commit、s2-c1 の台本の書き換えと s2-c2 の「落ちた」、s3-c1 の `daihon view --serve --port 18787`、
# s3-c2 の 1 行の書き換え、s3-c3 の POST /、s3-c6〜s3-c9 の合言葉つきの送信（承認・通った 2 件・落ちた・作り直しを頼む））のあと、
# 見本の発見 f-20261202-session-handoff-1.json を写して id を f-20261202-session-handoff-9、kind を stuck にしたものを置き、ページを取り直す。
# 確かめること（ページは sed で文字にして読む。「くわしく」が閉じているかだけは HTML で見る）:
#   - 「あなたがやること」に判断として詰まりの知らせがあり、何が起きたかに発見の要約が出て、閉じた「くわしく」の中に sakka consult --finding の打ち方がある
#   - 同じく判断として先行調査 notify-permission の条件つき可があり、閉じた「くわしく」の中に sakka consult --spike notify-permission の打ち方がある
#   - シナリオの一覧（状態ごと）で session-handoff が、発見を置く前は「作業中」、取り直したあとは「手が要る」に入っている
set -u

PATH="${PATH}:/usr/sbin:/usr/bin:/bin"
if ! command -v daihon >/dev/null 2>&1; then
  if [ -x "${HOME}/Gekidan/.tools/bin/daihon" ]; then
    PATH="${HOME}/Gekidan/.tools/bin:${PATH}"
  else
    echo "daihon が見つからないので実行できない" >&2
    exit 77
  fi
fi
for c in git perl curl sed grep; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が無いので実行できない" >&2; exit 77; }
done
[ -d "Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無いので実行できない" >&2; exit 77; }

PORT=18787
BASE="http://127.0.0.1:${PORT}"
if curl -s -o /dev/null --max-time 2 "${BASE}/" 2>/dev/null; then
  echo "ポート ${PORT} をほかのプロセスが使っているので実行できない" >&2
  exit 77
fi

ROOT="$(pwd)"
mkdir -p "${ROOT}/.tmp"
D="$(mktemp -d "${ROOT}/.tmp/try-view.XXXXXX")" || { echo "NG: 一時フォルダが作れない"; exit 1; }
SPID=""
cleanup() {
  if [ -n "${SPID}" ] && kill -0 "${SPID}" 2>/dev/null; then
    kill -INT "${SPID}" 2>/dev/null
    i=0
    while kill -0 "${SPID}" 2>/dev/null && [ "${i}" -lt 50 ]; do sleep 0.1; i=$((i+1)); done
    kill -KILL "${SPID}" 2>/dev/null
    wait "${SPID}" 2>/dev/null
  fi
  rm -rf "${D}"
}
trap cleanup EXIT
trap 'exit 1' INT TERM

if [ -z "$(git config user.email 2>/dev/null)" ]; then
  export GIT_AUTHOR_NAME="kantoku-verify" GIT_AUTHOR_EMAIL="verify@example.invalid"
  export GIT_COMMITTER_NAME="kantoku-verify" GIT_COMMITTER_EMAIL="verify@example.invalid"
fi

# 下ごしらえ（s1-c1・s2-c1）
(
  cp -R "${ROOT}/Daihon/examples/v2/." "${D}" && cd "${D}" && git init -q && git add -A && git commit -qm base \
    && perl -pi -e 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md \
    && perl -pi -e 's/一覧で確かめる/一覧で名前を確かめる/' daihon/scenarios.md \
    && perl -0pi -e 's/- \x60session-archive\x60.*?\n  - after: session-start\n//s; s/(## 見送り\n)/$1- \x60session-archive\x60 [P3] \@solo-dev: 終わったセッションを片づける\n  - reason: 片づけるほどセッションを溜める人がいない\n/' daihon/scenarios.md \
    && daihon check done-notify s2-c2 --fail --reason '本文の字が小さい'
) > "${D}/prep.log" 2>&1
code=$?
if [ "${code}" -ne 0 ]; then
  cat "${D}/prep.log"
  echo "NG: 下ごしらえのコマンドが終了コード ${code} で終わった"
  exit 1
fi
cd "${D}" || { echo "NG: 一時フォルダに入れない"; exit 1; }

# 下ごしらえ（s3-c1）: サーバを起動したままにする
daihon view --serve --port ${PORT} > server.log 2>&1 < /dev/null &
SPID=$!
up=0
i=0
while [ "${i}" -lt 100 ]; do
  kill -0 "${SPID}" 2>/dev/null || break
  if curl -s -o /dev/null --max-time 2 "${BASE}/"; then up=1; break; fi
  sleep 0.1
  i=$((i+1))
done
if [ "${up}" -ne 1 ]; then
  cat server.log
  echo "NG: 下ごしらえの daihon view --serve --port ${PORT} が応答しなかった"
  exit 1
fi
curl -s --max-time 5 "${BASE}/" > served.html

# 下ごしらえ（s3-c2・s3-c3）
perl -pi -e 's/セッションの名前を後から変える/セッションの名前をあとで付け直す/' daihon/scenarios.md
curl -s --max-time 5 "${BASE}/" > /dev/null
curl -s -o /dev/null --max-time 5 -X POST "${BASE}/"

# 下ごしらえ（s3-c6〜s3-c9）: ページに埋め込まれた送信の先と合言葉で、ボタンと同じ送信を送る
send() {
  local what="$1"; shift
  curl -s --max-time 5 "${BASE}/" > cur.html
  local rec tok
  rec="$(perl -ne 'if (/<body[^>]*\bdata-record="([^"]*)"/) { print $1; exit }' cur.html)"
  tok="$(perl -ne 'if (/<body[^>]*\bdata-token="([^"]*)"/) { print $1; exit }' cur.html)"
  [ -n "${rec}" ] || rec="/record"
  if [ -z "${tok}" ]; then
    echo "NG: 下ごしらえ（${what}）でページに合言葉が見つからない"; return 1
  fi
  local args=()
  local kv
  for kv in "$@"; do args+=(--data-urlencode "${kv}"); done
  local hc
  hc="$(curl -s -o send.out -w '%{http_code}' --max-time 10 -X POST "${BASE}${rec}" "${args[@]}" --data-urlencode "token=${tok}")"
  case "${hc}" in
    2*) return 0 ;;
    *) cat send.out; echo; echo "NG: 下ごしらえ（${what}）の送信が ${hc} で断られた"; return 1 ;;
  esac
}
send "two-machine-dev の承認" do=approve persona=two-machine-dev || exit 1
send "done-notify s1-c1 の通った" do=pass scenario=done-notify check=s1-c1 || exit 1
send "done-notify s2-c2 の通った" do=pass scenario=done-notify check=s2-c2 || exit 1
send "done-notify s1-c1 の落ちた" do=fail scenario=done-notify check=s1-c1 "reason=許可の確認が出なかった" || exit 1
send "done-notify s1-c1 の作り直しを頼む" do=redo scenario=done-notify check=s1-c1 || exit 1

# 発見を置く前のページ
curl -s --max-time 5 "${BASE}/" > before.html
sed -e 's/<[^>]*>/ /g' before.html > before.txt

# s3-c10 の操作
SRC="daihon/state/findings/f-20261202-session-handoff-1.json"
DST="daihon/state/findings/f-20261202-session-handoff-9.json"
[ -f "${SRC}" ] || { echo "NG: 見本の発見 ${SRC} が無い"; exit 1; }
perl -0pe 's/("id"\s*:\s*)"f-20261202-session-handoff-1"/$1"f-20261202-session-handoff-9"/; s/("kind"\s*:\s*)"[^"]*"/$1"stuck"/' "${SRC}" > "${DST}"
if ! grep -q '"id"[[:space:]]*:[[:space:]]*"f-20261202-session-handoff-9"' "${DST}" || ! grep -q '"kind"[[:space:]]*:[[:space:]]*"stuck"' "${DST}"; then
  cat "${DST}"
  echo "NG: 写した発見の id と kind を書き換えられなかった"
  exit 1
fi
curl -s --max-time 5 "${BASE}/" > after.html
sed -e 's/<[^>]*>/ /g' after.html > after.txt
[ -s after.html ] || { echo "NG: 取り直したページが空"; exit 1; }

fail=0
SUMMARY="仮想の 2 台では通ったが、実機の 2 台では引き継ぎの記録が届かない"
CF="sakka consult --finding f-20261202-session-handoff-9"
CS="sakka consult --spike notify-permission"

# 「あなたがやること」の欄（文字にしたページで、見出しから「前回見たときからの変更」の見出しの手前まで）
todo="$(awk '/あなたがやること/ { on = 1 } on && /前回見たときからの変更/ { exit } on { print }' after.txt)"
if [ -z "${todo}" ]; then
  echo "NG: 取り直したページに「あなたがやること」の欄が無い"
  exit 1
fi

# 打ち方の行から前へ、1 つ前の打ち方の行（か欄の始め）までを、その項目のかたまりとして取り出す
chunk_of() {
  printf '%s\n' "${todo}" | awk -v key="$1" '
    index($0, "sakka consult") > 0 && index($0, key) == 0 { buf = ""; next }
    { buf = buf $0 "\n" }
    index($0, key) > 0 { printf "%s", buf; exit }'
}
cf_chunk="$(chunk_of "${CF}")"
cs_chunk="$(chunk_of "${CS}")"

if [ -z "${cf_chunk}" ]; then
  echo "NG: 「あなたがやること」に ${CF} の打ち方が無い"; fail=1
else
  printf '%s\n' "${cf_chunk}" | grep -q '詰まりの知らせ' || { echo "NG: ${CF} の項目に「詰まりの知らせ」が無い"; fail=1; }
  printf '%s\n' "${cf_chunk}" | grep -q '判断' || { echo "NG: 詰まりの知らせの項目が判断として出ていない"; fail=1; }
  printf '%s\n' "${cf_chunk}" | grep -F '何が起きたか' | grep -qF "${SUMMARY}" \
    || { echo "NG: 詰まりの知らせの何が起きたかに発見の要約「${SUMMARY}」が出ない"; fail=1; }
fi
if [ -z "${cs_chunk}" ]; then
  echo "NG: 「あなたがやること」に ${CS} の打ち方が無い"; fail=1
else
  printf '%s\n' "${cs_chunk}" | grep -q 'notify-permission' || { echo "NG: ${CS} の項目に notify-permission が無い"; fail=1; }
  printf '%s\n' "${cs_chunk}" | grep -q '条件つき可' || { echo "NG: notify-permission の項目に「条件つき可」が無い"; fail=1; }
  printf '%s\n' "${cs_chunk}" | grep -q '判断' || { echo "NG: notify-permission の条件つき可が判断として出ていない"; fail=1; }
fi

# 打ち方が「あなたがやること」の中で、閉じた（open の無い）「くわしく」の <details> の中にだけあるか（HTML で見る）
check_closed() {
  perl -0777 -e '
    my ($key) = @ARGV[0]; local $/; open my $f, "<", $ARGV[1] or die; my $h = <$f>;
    my $s = index($h, "あなたがやること"); my $e = index($h, "前回見たときからの変更", $s);
    exit 3 if $s < 0 || $e < 0;
    my $t = substr($h, $s, $e - $s);
    my $n = 0; my $pos = 0;
    while (($pos = index($t, $key, $pos)) >= 0) {
      $n++;
      my $pre = substr($t, 0, $pos);
      my $depth = 0; my $tag = "";
      while ($pre =~ /(<details\b[^>]*>|<\/details>)/g) {
        if ($1 =~ /^<\//) { $depth--; $tag = "" if $depth <= 0 } else { $depth++; $tag = $1; $tag .= substr($pre, pos($pre), 200) }
      }
      exit 4 if $depth <= 0;
      exit 5 if $tag =~ /^<details\b[^>]*\bopen\b/;
      exit 6 if $tag !~ /^<details\b[^>]*>\s*<summary[^>]*>\s*くわしく/;
      $pos += length $key;
    }
    exit($n ? 0 : 2);
  ' "$1" after.html
}
for key in "${CF}" "${CS}"; do
  check_closed "${key}"
  r=$?
  case "${r}" in
    0) : ;;
    2) echo "NG: 取り直したページの「あなたがやること」の HTML に ${key} が無い"; fail=1 ;;
    3) echo "NG: 取り直したページの HTML で「あなたがやること」の欄が見つからない"; fail=1 ;;
    4) echo "NG: ${key} が「くわしく」（<details>）の外に出ている"; fail=1 ;;
    5) echo "NG: ${key} の入った「くわしく」が開いた（open の）状態になっている"; fail=1 ;;
    6) echo "NG: ${key} の入った <details> の見出しが「くわしく」でない"; fail=1 ;;
    *) echo "NG: ${key} の「くわしく」を調べられなかった（${r}）"; fail=1 ;;
  esac
done

# シナリオの一覧（状態ごとの並び）で session-handoff の行がどの組に入っているか
group_of() {
  awk '
    /状態ごと/ && !tabs { tabs = 1; next }
    !tabs { next }
    /^[[:space:]]*(手が要る|作業中|まだ確かめていない|詳細なし|通った)[[:space:]]+[0-9]+[[:space:]]*$/ {
      g = $0; sub(/^[[:space:]]+/, "", g); sub(/[[:space:]]+[0-9]+[[:space:]]*$/, "", g); next
    }
    /(^|[^A-Za-z0-9-])session-handoff( ·|[[:space:]]+·)/ { print g; exit }
  ' "$1"
}
gb="$(group_of before.txt)"
ga="$(group_of after.txt)"
if [ "${gb}" != "作業中" ]; then
  echo "NG: 発見を置く前のページで session-handoff が「作業中」でなく「${gb:-見つからない}」に入っている"; fail=1
fi
if [ "${ga}" != "手が要る" ]; then
  echo "NG: 取り直したページで session-handoff が「手が要る」でなく「${ga:-見つからない}」に入っている"; fail=1
fi

if [ "${fail}" -eq 0 ]; then
  echo "OK: 詰まりの知らせ（要約と閉じた「くわしく」の ${CF}）と notify-permission の条件つき可（閉じた「くわしく」の ${CS}）が判断に出て、session-handoff が「作業中」から「手が要る」に移った"
fi
exit "${fail}"
