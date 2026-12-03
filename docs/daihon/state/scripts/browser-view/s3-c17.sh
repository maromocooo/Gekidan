#!/usr/bin/env bash
# daihon-check: browser-view/s3-c17
# def-hash: sha256:30bafbc23ca3a5b4651c9b03dcfc13aacf2b37c86d4ca3d7cdfb8ee5b5fe0167
#
# 下ごしらえは s3-c16 と同じ（Daihon/examples/v2 を写して commit、s2-c1 の書き換えと記録、`daihon view --serve --port 18787`、
# s3-c2・s3-c3、s3-c5 のページの取得、s3-c6〜s3-c8 の記録を CLI で代え、s3-c10 の詰まりの発見、s3-c11 の commit と
# ペルソナへの 1 行の追加、s3-c12 の page2.html）。s3-c13 の承認は CLI で代え、s3-c16 は状態を変えないので省く。
# そのあと s3-c17 の操作を踏む:
#   perl で .kantoku/watch/watch.lock を 15 秒つかんだまま（つかんだことを確かめてから）、
#   page2.html の done-notify の s1-c1 の「通った」のボタンの data-* から送信の先・合言葉・送る中身を読み
#   （ボタンに無い送信の先・合言葉は、ページの data-record・data-token から読む）、同じ送信を `curl -s --max-time 5` で送り、
#   `daihon check done-notify s2-c2 --fail --reason '見張りの最中に記録した'` を打ち、
#   `jq -r '.checks["s1-c1"].result.state, .checks["s2-c2"].result.state, .checks["s2-c2"].result.by' daihon/state/scenarios/done-notify.json`
# 確かめること:
#   - 送信が 5 秒以内に終わり、`2` で始まる番号が返る
#   - daihon check の終了コードが 0
#   - jq の出力が passed・failed・human
#   - そのあいだ perl がロックをつかんだまま（まだ動いている）
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}:/usr/sbin:/usr/bin:/bin"
PORT=18787
BASE="http://127.0.0.1:${PORT}"

for cmd in git daihon perl curl lsof python3 jq; do
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    echo "SKIP: ${cmd} が見つからない" >&2
    exit 77
  fi
done
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "SKIP: Daihon/examples/v2 が無い" >&2
  exit 77
fi
if lsof -nP -iTCP:${PORT} -sTCP:LISTEN >/dev/null 2>&1; then
  echo "SKIP: ポート ${PORT} をすでにほかのプロセスが使っている" >&2
  exit 77
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s3-c17.XXXXXX")" || exit 77
SERVER_PID=""
PERL_PID=""
cleanup() {
  if [ -n "${PERL_PID}" ] && kill -0 "${PERL_PID}" 2>/dev/null; then
    kill -TERM "${PERL_PID}" 2>/dev/null
    wait "${PERL_PID}" 2>/dev/null
  fi
  if [ -n "${SERVER_PID}" ] && kill -0 "${SERVER_PID}" 2>/dev/null; then
    kill -INT "${SERVER_PID}" 2>/dev/null
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      kill -0 "${SERVER_PID}" 2>/dev/null || break
      sleep 0.5
    done
    kill -KILL "${SERVER_PID}" 2>/dev/null
    wait "${SERVER_PID}" 2>/dev/null
  fi
  rm -rf "${WORK}"
}
trap cleanup EXIT
trap 'exit 1' INT TERM

cp -R "${ROOT}/Daihon/examples/v2" "${WORK}/try-view" || { echo "FAIL: 例のコピーに失敗" >&2; exit 1; }
cd "${WORK}/try-view" || exit 1

G="git -c user.name=kantoku -c user.email=kantoku@example.invalid -c commit.gpgsign=false"

# 下ごしらえ（s1-c1）
( git init -q && ${G} add -A && ${G} commit -qm base )
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s1-c1 の git init と commit）の終了コードが ${rc}" >&2
  exit 1
fi

# 下ごしらえ（s2-c1 のうち台本と状態を変える部分）
(
  perl -pi -e 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md &&
  perl -pi -e 's/一覧で確かめる/一覧で名前を確かめる/' daihon/scenarios.md &&
  perl -0pi -e 's/- \x60session-archive\x60.*?\n  - after: session-start\n//s; s/(## 見送り\n)/$1- \x60session-archive\x60 [P3] \@solo-dev: 終わったセッションを片づける\n  - reason: 片づけるほどセッションを溜める人がいない\n/' daihon/scenarios.md &&
  daihon check done-notify s2-c2 --fail --reason '本文の字が小さい' >/dev/null
)
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s2-c1 の perl と daihon check）の終了コードが ${rc}" >&2
  exit 1
fi

# 下ごしらえ（s3-c1）: サーバを起動したままにする
SERVER_LOG="${WORK}/server.log"
daihon view --serve --port ${PORT} >"${SERVER_LOG}" 2>&1 &
SERVER_PID=$!
up=0
for _ in $(seq 1 40); do
  kill -0 "${SERVER_PID}" 2>/dev/null || break
  if lsof -nP -a -p "${SERVER_PID}" -iTCP:${PORT} -sTCP:LISTEN >/dev/null 2>&1; then
    up=1; break
  fi
  sleep 0.25
done
if [ "${up}" -ne 1 ]; then
  echo "FAIL: 下ごしらえ（s3-c1 の daihon view --serve --port ${PORT}）が待ち受けを始めなかった。サーバの出力:" >&2
  cat "${SERVER_LOG}" >&2
  exit 1
fi
curl -s --max-time 5 "${BASE}/" > served.html || { echo "FAIL: 下ごしらえ（s3-c1 の curl）に失敗" >&2; exit 1; }

# 下ごしらえ（s3-c2・s3-c3）
perl -pi -e 's/セッションの名前を後から変える/セッションの名前をあとで付け直す/' daihon/scenarios.md || exit 1
curl -s --max-time 5 "${BASE}/" > /dev/null
curl -s -o /dev/null --max-time 5 -X POST "${BASE}/"

# 下ごしらえ（s3-c5）: 記録を付ける前のページを取っておく（s1-c1 の「通った」の送信の形を読むため）
curl -s --max-time 5 "${BASE}/" > page.html

# 下ごしらえ（s3-c6〜s3-c8）: ボタンと同じ記録を CLI で付ける
(
  daihon approve persona two-machine-dev >/dev/null &&
  daihon check done-notify s1-c1 --pass >/dev/null &&
  daihon check done-notify s2-c2 --pass >/dev/null &&
  daihon check done-notify s1-c1 --fail --reason '許可の確認が出なかった' >/dev/null
)
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s3-c6〜s3-c8 の記録）の終了コードが ${rc}" >&2
  exit 1
fi

# 下ごしらえ（s3-c10）: 見本の発見を写して id と kind を変えて置く
SRC=daihon/state/findings/f-20261202-session-handoff-1.json
DST=daihon/state/findings/f-20261202-session-handoff-9.json
if [ ! -f "${SRC}" ]; then
  echo "FAIL: 見本の発見 ${SRC} が無い" >&2
  exit 1
fi
python3 -I - "${SRC}" "${DST}" <<'COPY_PY' || { echo "FAIL: 発見を写せなかった" >&2; exit 1; }
import sys, json
src, dst = sys.argv[1], sys.argv[2]
d = json.load(open(src, encoding="utf-8"))
d["id"] = "f-20261202-session-handoff-9"
d["kind"] = "stuck"
with open(dst, "w", encoding="utf-8") as f:
    json.dump(d, f, ensure_ascii=False, indent=2)
    f.write("\n")
COPY_PY

# 下ごしらえ（s3-c11）: commit してから two-machine-dev の「## 環境」の下に 1 行足す
( git add -A && ${G} commit -qm approved )
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s3-c11 の commit）の終了コードが ${rc}" >&2
  exit 1
fi
perl -pi -e 's/^(## 環境\n)/$1- 外出先ではタブレットも使う\n/' daihon/personas/two-machine-dev.md || exit 1


# 下ごしらえ（s3-c12）
curl -s --max-time 5 "${BASE}/" > page2.html
rc=$?
if [ "${rc}" -ne 0 ] || [ ! -s page2.html ]; then
  echo "FAIL: 下ごしらえ（s3-c12 の curl）でページを取れなかった（終了コード ${rc}）" >&2
  exit 1
fi


# 下ごしらえ（s3-c13）: two-machine-dev の承認を CLI で代える
daihon approve persona two-machine-dev >/dev/null || { echo "FAIL: 下ごしらえ（s3-c13 の承認）に失敗" >&2; exit 1; }

# page2.html の done-notify の s1-c1 の「通った」のボタンの data-* から、送信の先・合言葉・送る中身を読む。
# 出力: REQ<TAB>送り先 URL<TAB>本文（x-www-form-urlencoded）<TAB>読んだページ / MISSING<TAB>理由 / NOTSAME<TAB>URL
cat > "${WORK}/parse17.py" <<'PY'
import sys
from html.parser import HTMLParser
from urllib.parse import urljoin, urlencode, urlparse

base, path = sys.argv[1], sys.argv[2]

def camel(name):
    parts = name.split("-")
    return parts[0] + "".join(p[:1].upper() + p[1:] for p in parts[1:])

class P(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.page = {}; self.buttons = []; self.btn = None
    def handle_starttag(self, tag, attrs):
        a = {k: (v or "") for k, v in attrs}
        data = [(k[5:], v) for k, v in attrs if k.startswith("data-")]
        if tag in ("body", "html", "main"):
            for k, v in data:
                self.page.setdefault(k, v or "")
        elif tag == "button":
            self.btn = {"data": [(k, v or "") for k, v in data], "text": ""}
            self.buttons.append(self.btn)
    def handle_endtag(self, tag):
        if tag == "button": self.btn = None
    def handle_data(self, d):
        if self.btn is not None: self.btn["text"] += d

try:
    html = open(path, encoding="utf-8", errors="replace").read()
except OSError:
    print("MISSING\t" + path + " を読めない"); sys.exit(0)
p = P(); p.feed(html)
URL_KEYS = ("record", "action", "url", "endpoint", "href", "post")
for b in p.buttons:
    d = dict(b["data"])
    if not d: continue
    if d.get("scenario") != "done-notify" or d.get("check") != "s1-c1": continue
    if "通った" not in b["text"]: continue
    url_key = next((k for k in URL_KEYS if d.get(k, "").startswith("/") or d.get(k, "").startswith("http")), None)
    target = d.get(url_key) if url_key else next((p.page[k] for k in URL_KEYS if p.page.get(k)), "")
    tok = d.get("token") or p.page.get("token", "")
    if not target:
        print("MISSING\tボタンにもページにも送信の先（data-record など）が無い"); sys.exit(0)
    if not tok:
        print("MISSING\tボタンにもページにも合言葉（data-token）が無い"); sys.exit(0)
    url = urljoin(base + "/", target)
    u, bu = urlparse(url), urlparse(base)
    if (u.scheme, u.netloc) != (bu.scheme, bu.netloc):
        print("NOTSAME\t" + url); sys.exit(0)
    fields = [(camel(k), v) for k, v in b["data"] if k not in ("token", url_key)]
    fields.append(("token", tok))
    print("\t".join(["REQ", url, urlencode(fields), path])); sys.exit(0)
print("MISSING\t" + path + " に、data-* を持つ done-notify の s1-c1 の「通った」のボタンが無い")
PY

python3 -I "${WORK}/parse17.py" "${BASE}" page2.html > "${WORK}/req17.tsv" 2>"${WORK}/parse17.err"
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "FAIL: ページを読み取れなかった:" >&2; cat "${WORK}/parse17.err" >&2
  exit 1
fi
IFS=$'\t' read -r kind17 url17 body17 src17 < "${WORK}/req17.tsv"
case "${kind17}" in
  REQ) ;;
  MISSING) echo "FAIL: ${url17}" >&2; exit 1 ;;
  NOTSAME) echo "FAIL: 「通った」の送り先がこのページのサーバではない（${url17}）" >&2; exit 1 ;;
  *) echo "FAIL: ページから送信を読み取れなかった" >&2; exit 1 ;;
esac
echo "送り先: ${url17}（${src17} から読んだ）"

# s3-c17 の操作: Kantoku の見張りがつかむのと同じロックをつかむ
perl -MFcntl=:flock -e 'mkdir ".kantoku"; mkdir ".kantoku/watch"; open my $f, ">>", ".kantoku/watch/watch.lock" or die; flock($f, LOCK_EX) or die; sleep 15' &
PERL_PID=$!

# perl がロックをつかんだことを確かめる（ほかからつかもうとして、つかめないこと）
held=0
for _ in $(seq 1 40); do
  kill -0 "${PERL_PID}" 2>/dev/null || break
  if [ -f .kantoku/watch/watch.lock ]; then
    perl -MFcntl=:flock -e 'open my $f, ">>", ".kantoku/watch/watch.lock" or exit 2; exit(flock($f, LOCK_EX | LOCK_NB) ? 1 : 0)'
    if [ $? -eq 0 ]; then held=1; break; fi
  fi
  sleep 0.1
done
if [ "${held}" -ne 1 ]; then
  echo "FAIL: perl が .kantoku/watch/watch.lock をつかめなかった" >&2
  exit 1
fi
echo "OK: perl（プロセス番号 ${PERL_PID}）が見張りのロックをつかんでいる"

fail=0

# 合言葉つきで s1-c1 の「通った」を送る
t0=$(perl -MTime::HiRes=time -e 'printf "%.3f", time')
code="$(curl -s --max-time 5 -o "${WORK}/resp17.txt" -w '%{http_code}' -X POST \
  -H 'Content-Type: application/x-www-form-urlencoded' --data-binary "${body17}" "${url17}")"
crc=$?
t1=$(perl -MTime::HiRes=time -e 'printf "%.3f", time')
elapsed="$(perl -e "printf '%.2f', ${t1} - ${t0}")"
if [ "${crc}" -ne 0 ]; then
  echo "FAIL: 送信が 5 秒以内に終わらなかったか失敗した（curl の終了コード ${crc}、${elapsed} 秒、番号 ${code}）" >&2
  fail=1
elif [ "${code#2}" != "${code}" ] && [ -n "${code}" ]; then
  echo "OK: 送信に ${code} が返った（${elapsed} 秒）"
else
  echo "FAIL: 送信に ${code} が返った（2 で始まらない、${elapsed} 秒）: $(head -c 300 "${WORK}/resp17.txt")" >&2
  fail=1
fi

# daihon check を打つ
daihon check done-notify s2-c2 --fail --reason '見張りの最中に記録した' > "${WORK}/check.log" 2>&1
drc=$?
if [ "${drc}" -eq 0 ]; then
  echo "OK: daihon check の終了コードが 0"
else
  echo "FAIL: daihon check の終了コードが ${drc}:" >&2; cat "${WORK}/check.log" >&2
  fail=1
fi

# jq で読む
jout="$(jq -r '.checks["s1-c1"].result.state, .checks["s2-c2"].result.state, .checks["s2-c2"].result.by' daihon/state/scenarios/done-notify.json 2>&1)"
jrc=$?
jflat="$(printf '%s' "${jout}" | tr '\n' ' ')"
if [ "${jrc}" -eq 0 ] && [ "${jout}" = "$(printf 'passed\nfailed\nhuman')" ]; then
  echo "OK: jq の出力が passed・failed・human"
else
  echo "FAIL: jq の出力が passed・failed・human ではない（終了コード ${jrc}）: ${jflat}" >&2
  fail=1
fi

# このあいだ perl がロックをつかんだままだったこと
if kill -0 "${PERL_PID}" 2>/dev/null; then
  echo "OK: jq のあとも perl はまだロックをつかんでいる"
else
  echo "FAIL: jq のときには perl が終わっていた（ロックをつかんだままの記録になっていない）" >&2
  fail=1
fi

exit "${fail}"
