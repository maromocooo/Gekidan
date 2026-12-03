#!/usr/bin/env bash
# daihon-check: browser-view/s3-c19
# def-hash: sha256:1f8c534d1a78a12bb734f36f2ce68c2998de0a27c9b5636f46f8b037f826f179
#
# 下ごしらえは s3-c17 と同じ（Daihon/examples/v2 を写して commit、s2-c1 の書き換えと記録、`daihon view --serve --port 18787`、
# s3-c2・s3-c3、s3-c5 のページの取得、s3-c6〜s3-c8 の記録を CLI で代え、s3-c10 の詰まりの発見、s3-c11 の commit と
# ペルソナへの 1 行の追加、s3-c12 の page2.html、s3-c13 の承認を CLI で代える）。s3-c17 の 2 つの記録も CLI で代える
# （s1-c1 の「通った」、s2-c2 の「落ちた」）。そのあと s3-c19 の操作を踏む:
#   Daihon の README（README.md・README.ja.md）から「状態のファイルを書く瞬間のロック」の説明を探し、
#   書かれたロックのファイル（`…lock` のパス）とつかみ方（flock か、ディレクトリを作るか）を読み取る。
#   1 回目: そのロックを 2 秒つかんだまま、合言葉つきで done-notify の s2-c2 の「通った」を送る。
#   2 回目: 同じロックを 30 秒つかんだまま、daihon/state/ の下のファイルの shasum を控え、
#           s1-c1 の「落ちた」を理由「長いロック」をつけて `curl -s -i --max-time 15` で送る。
# 確かめること:
#   - README にロックのファイルとつかみ方が書かれている（書かれていなければ、書かれたつかみ方でつかめないので落とす）
#   - 1 回目: `2` で始まる番号が返り、その応答はロックが外れてから返った（ロックを外す直前に置いた印がある）。
#             done-notify.json の s2-c2 が by: human の passed になる
#   - 2 回目: 送ってから 10 秒以内に応答が返り、番号が `2` で始まらず、本文が理由の入った JSON。
#             daihon/state/ の下のファイルの shasum が控えたものと 1 つも変わらない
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s3-c19.XXXXXX")" || exit 77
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


# 下ごしらえ（s3-c17）: 2 つの記録を CLI で代える
(
  daihon check done-notify s1-c1 --pass >/dev/null &&
  daihon check done-notify s2-c2 --fail --reason '見張りの最中に記録した' >/dev/null
)
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s3-c17 の記録）の終了コードが ${rc}" >&2
  exit 1
fi

# s3-c19 の操作: Daihon の README から「状態のファイルを書く瞬間のロック」のファイルとつかみ方を読む
# 出力: LOCK<TAB>flock|mkdir<TAB>パス<TAB>読んだファイル / MISSING<TAB>理由
cat > "${WORK}/readme.py" <<'PY'
import sys, re
texts = []
for path in sys.argv[1:]:
    try:
        texts.append((path, open(path, encoding="utf-8", errors="replace").read()))
    except OSError:
        pass
if not texts:
    print("MISSING\tDaihon の README が無い"); sys.exit(0)

LOCKWORD = re.compile(r"ロック|lock", re.I)
STATEWORD = re.compile(r"状態|state", re.I)
WRITEWORD = re.compile(r"書|write", re.I)

def chunks(text):
    # 段落（空行区切り）と、見出しごとの節の両方を候補にする
    paras = [p for p in re.split(r"\n\s*\n", text)]
    secs = re.split(r"\n(?=#{1,6} )", "\n" + text)
    return paras + secs

def lock_paths(chunk):
    out = []
    for tok in re.findall(r"`([^`\n]+)`", chunk):
        t = tok.strip()
        if " " in t:
            # コマンドの中のパス（perl の open … ">>", "…lock" など）
            for m in re.finditer(r"""["']([^"'\s]*lock[^"'\s]*)["']""", t, re.I):
                out.append(m.group(1))
            continue
        if re.search(r"lock", t, re.I) and ("/" in t or t.endswith(".lock")) and not re.search(r"(^|/)watch\.lock$", t):
            out.append(t)
    return out

def method(chunk):
    if re.search(r"flock|LOCK_EX|fcntl|lockf|排他", chunk, re.I):
        return "flock"
    if re.search(r"mkdir|ディレクトリを作", chunk, re.I):
        return "mkdir"
    return ""

best = None
for path, text in texts:
    for c in chunks(text):
        if not (LOCKWORD.search(c) and STATEWORD.search(c) and WRITEWORD.search(c)):
            continue
        ps = lock_paths(c)
        m = method(c)
        if ps and m:
            # 段落が短いほど（説明そのものに近いほど）よい
            cand = (len(c), m, ps[0], path)
            if best is None or cand[0] < best[0]:
                best = cand
if best is None:
    print("MISSING\tDaihon の README に「状態のファイルを書く瞬間のロック」のファイル（…lock のパス）とつかみ方（flock・ディレクトリを作る）が書かれていない")
    sys.exit(0)
print("\t".join(["LOCK", best[1], best[2], best[3]]))
PY

python3 -I "${WORK}/readme.py" "${ROOT}/Daihon/README.md" "${ROOT}/Daihon/README.ja.md" > "${WORK}/lock.tsv" 2>"${WORK}/readme.err"
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "FAIL: README を読み取れなかった:" >&2; cat "${WORK}/readme.err" >&2
  exit 1
fi
IFS=$'\t' read -r lkind lmethod lpath lsrc < "${WORK}/lock.tsv"
if [ "${lkind}" != "LOCK" ]; then
  echo "FAIL: ${lmethod}" >&2
  exit 1
fi
lpath="${lpath#./}"
case "${lpath}" in
  /*|*..*) echo "FAIL: README に書かれたロックのパスが台本のリポジトリの中を指していない（${lpath}）" >&2; exit 1 ;;
esac
echo "README（${lsrc#"${ROOT}"/}）のロック: ${lpath}（${lmethod}）"

# ページから done-notify の s2-c2 の「通った」と s1-c1 の「落ちた」の送信の形を読む。
# 合言葉はサーバごとに 1 つなので、いま取り直したページ（page3.html）のものを使う。
curl -s --max-time 5 "${BASE}/" > page3.html || { echo "FAIL: ページを取り直せなかった" >&2; exit 1; }
# 出力（2 行）: REQ<TAB>pass|fail<TAB>送り先 URL<TAB>Content-Type<TAB>本文 / MISSING<TAB>理由 / NOTSAME<TAB>URL
cat > "${WORK}/parse19.py" <<'PY'
import sys, re, json
from html.parser import HTMLParser
from urllib.parse import urljoin, urlencode, urlparse

base, paths = sys.argv[1], sys.argv[2:]
TOKEN_RE = re.compile(r"(token|csrf|secret|nonce|passphrase|aikotoba|合言葉)", re.I)

class P(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.forms = []; self.form = None; self.buttons = []; self.btn = None
        self.scripts = []; self.in_script = False; self.metas = []; self.all_attrs = []
    def handle_starttag(self, tag, attrs):
        a = {k: (v or "") for k, v in attrs}
        self.all_attrs.append(a)
        if tag == "form":
            self.form = {"attrs": a, "fields": [], "text": ""}; self.forms.append(self.form)
        elif self.form is not None and tag in ("input", "textarea", "select") and a.get("name"):
            if a.get("type", "").lower() not in ("submit", "button", "image"):
                self.form["fields"].append((a["name"], a.get("value", "")))
        elif tag == "button":
            self.btn = {"attrs": a, "text": "", "form": self.form}; self.buttons.append(self.btn)
        elif tag == "meta":
            self.metas.append(a)
        elif tag == "script":
            self.in_script = True; self.scripts.append("")
    def handle_endtag(self, tag):
        if tag == "form": self.form = None
        elif tag == "button": self.btn = None
        elif tag == "script": self.in_script = False
    def handle_data(self, d):
        if self.btn is not None:
            self.btn["text"] += d
            if self.btn["form"] is not None: self.btn["form"]["text"] += d
        if self.in_script: self.scripts[-1] += d

pages = []
for path in paths:
    try:
        html = open(path, encoding="utf-8", errors="replace").read()
    except OSError:
        continue
    p = P(); p.feed(html); pages.append(p)
if not pages:
    print("MISSING\tページが読めない"); sys.exit(0)

def find_token(p):
    for f in p.forms:
        for k, v in f["fields"]:
            if TOKEN_RE.search(k) and v: return k, v
    for at in p.all_attrs:
        for k, v in at.items():
            if k.startswith("data-") and TOKEN_RE.search(k) and v: return k[5:], v
    for mt in p.metas:
        if TOKEN_RE.search(mt.get("name", "")) and mt.get("content"): return mt["name"], mt["content"]
    js = "\n".join(p.scripts)
    m = re.search(r"""(\w*(?:token|csrf|secret|nonce|passphrase|aikotoba)\w*)['"]?\s*[:=]\s*['"`]([^'"`\s]{8,})['"`]""", js, re.I)
    if m: return m.group(1), m.group(2)
    return "", ""

tname, token = find_token(pages[0])
if not token:
    print("MISSING\t取り直したページに埋め込まれた合言葉が見つからない"); sys.exit(0)

def build(do, check, label, reason):
    for p in pages:
        js = "\n".join(p.scripts)
        for f in p.forms:
            d = dict(f["fields"])
            if d.get("scenario") == "done-notify" and d.get("check") == check and (d.get("do") == do or label in f["text"]):
                action = f["attrs"].get("action") or "/"
                fields = [(k, token if TOKEN_RE.search(k) else v) for k, v in f["fields"]]
                if not any(TOKEN_RE.search(k) for k, _ in fields): fields.append((tname or "token", token))
                if reason is not None:
                    if any(k == "reason" for k, _ in fields):
                        fields = [(k, reason if k == "reason" else v) for k, v in fields]
                    else:
                        fields.append(("reason", reason))
                return action, "application/x-www-form-urlencoded", urlencode(fields)
        for b in p.buttons:
            a = b["attrs"]
            if b["form"] is None and label in b["text"] and "done-notify" in " ".join(a.values()) and check in " ".join(a.values()):
                m = re.search(r"""fetch\(\s*['"`]([^'"`$]+)['"`]""", js)
                action = a.get("data-action") or a.get("data-url") or a.get("data-endpoint") or (m.group(1) if m else "/record")
                fields = [(k[5:], v) for k, v in a.items() if k.startswith("data-") and k not in ("data-action", "data-url", "data-endpoint")]
                fields = [(k, token if TOKEN_RE.search(k) else v) for k, v in fields]
                if not any(TOKEN_RE.search(k) for k, _ in fields): fields.append((tname or "token", token))
                if reason is not None: fields.append(("reason", reason))
                if "JSON.stringify" in js:
                    return action, "application/json", json.dumps(dict(fields), ensure_ascii=False)
                return action, "application/x-www-form-urlencoded", urlencode(fields)
    return None

for do, check, label, reason in (("pass", "s2-c2", "通った", None), ("fail", "s1-c1", "落ちた", "長いロック")):
    r = build(do, check, label, reason)
    if r is None:
        print("MISSING\tページに done-notify の %s の「%s」の送信が無い" % (check, label)); sys.exit(0)
    action, ctype, body = r
    url = urljoin(base + "/", action)
    u, bu = urlparse(url), urlparse(base)
    if (u.scheme, u.netloc) != (bu.scheme, bu.netloc):
        print("NOTSAME\t" + url); sys.exit(0)
    print("\t".join(["REQ", do, url, ctype, body]))
PY

python3 -I "${WORK}/parse19.py" "${BASE}" page3.html page2.html page.html > "${WORK}/req19.tsv" 2>"${WORK}/parse19.err"
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "FAIL: ページを読み取れなかった:" >&2; cat "${WORK}/parse19.err" >&2
  exit 1
fi
first="$(head -n 1 "${WORK}/req19.tsv")"
case "${first}" in
  MISSING*) echo "FAIL: ${first#MISSING	}" >&2; exit 1 ;;
  NOTSAME*) echo "FAIL: 送り先がこのページのサーバではない（${first#NOTSAME	}）" >&2; exit 1 ;;
esac
IFS=$'\t' read -r k1 do1 url1 ctype1 body1 < <(sed -n 1p "${WORK}/req19.tsv")
IFS=$'\t' read -r k2 do2 url2 ctype2 body2 < <(sed -n 2p "${WORK}/req19.tsv")
if [ "${k1}" != "REQ" ] || [ "${k2}" != "REQ" ]; then
  echo "FAIL: ページから送信を読み取れなかった" >&2
  exit 1
fi

# ロックをつかむ（README に書かれたつかみ方で）。つかんだら READY を、外す直前に RELEASED を置く。
# 引数: 秒数 印のフォルダ
grab_lock() {
  local secs="$1" mark="$2"
  mkdir -p "$(dirname "${lpath}")"
  if [ "${lmethod}" = "flock" ]; then
    perl -MFcntl=:flock -e '
      my ($p, $s, $m) = @ARGV;
      open my $f, ">>", $p or die "open: $!";
      flock($f, LOCK_EX) or die "flock: $!";
      open my $r, ">", "$m/READY"; close $r;
      sleep $s;
      open my $x, ">", "$m/RELEASED"; close $x;
      flock($f, LOCK_UN); close $f;' "${lpath}" "${secs}" "${mark}" &
  else
    perl -e '
      my ($p, $s, $m) = @ARGV;
      until (mkdir $p) { select(undef, undef, undef, 0.05) }
      open my $r, ">", "$m/READY"; close $r;
      $SIG{TERM} = sub { rmdir $p; exit 0 };
      sleep $s;
      open my $x, ">", "$m/RELEASED"; close $x;
      rmdir $p;' "${lpath}" "${secs}" "${mark}" &
  fi
  PERL_PID=$!
  local i
  for i in $(seq 1 50); do
    [ -f "${mark}/READY" ] && return 0
    kill -0 "${PERL_PID}" 2>/dev/null || return 1
    sleep 0.1
  done
  return 1
}

send() {
  # 引数: URL Content-Type 本文 応答の書き先 時間の上限
  curl -s -i --max-time "$5" -X POST -H "Content-Type: $2" --data-binary "$3" "$1" > "$4"
}

now() { perl -MTime::HiRes=time -e 'printf "%.3f", time'; }

fail=0

# 1 回目: 2 秒つかんだまま s2-c2 の「通った」を送る
M1="${WORK}/m1"; mkdir -p "${M1}"
if ! grab_lock 2 "${M1}"; then
  echo "FAIL: README に書かれたつかみ方で ${lpath} をつかめなかった（1 回目）" >&2
  exit 1
fi
t0="$(now)"
send "${url1}" "${ctype1}" "${body1}" "${WORK}/resp1.txt" 15
crc=$?
t1="$(now)"
el1="$(perl -e "printf '%.2f', ${t1} - ${t0}")"
code1="$(awk 'NR==1 && /^HTTP\// {print $2}' "${WORK}/resp1.txt" | tr -d '\r')"
released_before=0
[ -f "${M1}/RELEASED" ] && released_before=1
wait "${PERL_PID}" 2>/dev/null
PERL_PID=""
if [ "${crc}" -ne 0 ]; then
  echo "FAIL: 1 回目の送信が失敗した（curl の終了コード ${crc}、${el1} 秒）" >&2
  fail=1
elif [ -n "${code1}" ] && [ "${code1#2}" != "${code1}" ]; then
  echo "OK: 1 回目に ${code1} が返った（${el1} 秒）"
else
  echo "FAIL: 1 回目に ${code1:-（番号なし）} が返った（2 で始まらない、${el1} 秒）: $(tail -c 300 "${WORK}/resp1.txt")" >&2
  fail=1
fi
if [ "${released_before}" -eq 1 ]; then
  echo "OK: 1 回目の応答はロックが外れてから返った"
else
  echo "FAIL: 1 回目の応答がロックの外れる前に返った（${el1} 秒。ロックが外れるのを待たずに書いた）" >&2
  fail=1
fi
j1="$(jq -r '.checks["s2-c2"].result.state + " " + .checks["s2-c2"].result.by' daihon/state/scenarios/done-notify.json 2>&1)"
if [ "${j1}" = "passed human" ]; then
  echo "OK: s2-c2 が人の記録の passed になった"
else
  echo "FAIL: s2-c2 が人の記録の passed になっていない（state と by: ${j1}）" >&2
  fail=1
fi

# 2 回目: 30 秒つかんだまま、shasum を控えて s1-c1 の「落ちた」を送る
M2="${WORK}/m2"; mkdir -p "${M2}"
if ! grab_lock 30 "${M2}"; then
  echo "FAIL: README に書かれたつかみ方で ${lpath} をつかめなかった（2 回目）" >&2
  exit 1
fi
(cd daihon/state && find . -type f -exec shasum {} + | sort) > "${WORK}/before.txt"
t0="$(now)"
send "${url2}" "${ctype2}" "${body2}" "${WORK}/resp2.txt" 15
crc=$?
t1="$(now)"
el2="$(perl -e "printf '%.2f', ${t1} - ${t0}")"
(cd daihon/state && find . -type f -exec shasum {} + | sort) > "${WORK}/after.txt"
still_held=0
[ ! -f "${M2}/RELEASED" ] && kill -0 "${PERL_PID}" 2>/dev/null && still_held=1
code2="$(awk 'NR==1 && /^HTTP\// {print $2}' "${WORK}/resp2.txt" | tr -d '\r')"
if [ "${still_held}" -ne 1 ]; then
  echo "FAIL: 2 回目の応答のときにロックがもう外れていた" >&2
  fail=1
fi
if [ "${crc}" -ne 0 ]; then
  echo "FAIL: 2 回目の送信に応答が返らなかった（curl の終了コード ${crc}、${el2} 秒）" >&2
  fail=1
elif perl -e "exit(${el2} <= 10 ? 0 : 1)"; then
  echo "OK: 2 回目は ${el2} 秒で応答が返った（10 秒以内）"
else
  echo "FAIL: 2 回目の応答まで ${el2} 秒かかった（10 秒を超えた）" >&2
  fail=1
fi
if [ -n "${code2}" ] && [ "${code2#2}" = "${code2}" ]; then
  echo "OK: 2 回目の番号は ${code2}（2 で始まらない）"
else
  echo "FAIL: 2 回目の番号が ${code2:-（番号なし）}（2 で始まらない番号ではない）" >&2
  fail=1
fi
# 本文（見出しのあと）が JSON で、理由（空でない文）が入っている
python3 -I - "${WORK}/resp2.txt" <<'PY'
import sys, json
raw = open(sys.argv[1], "rb").read().decode("utf-8", "replace").replace("\r\n", "\n")
parts = raw.split("\n\n", 1)
body = parts[1] if len(parts) > 1 else ""
try:
    v = json.loads(body)
except Exception:
    print("FAIL: 2 回目の本文が JSON ではない: " + body[:300], file=sys.stderr); sys.exit(1)
def strs(x):
    if isinstance(x, str): yield x
    elif isinstance(x, dict):
        for y in x.values(): yield from strs(y)
    elif isinstance(x, list):
        for y in x: yield from strs(y)
texts = [s.strip() for s in strs(v) if s.strip()]
if not texts:
    print("FAIL: 2 回目の JSON に理由の文が無い: " + body[:300], file=sys.stderr); sys.exit(1)
print("OK: 2 回目の本文は理由の入った JSON: " + max(texts, key=len))
PY
[ $? -eq 0 ] || fail=1
if diff "${WORK}/before.txt" "${WORK}/after.txt" > "${WORK}/diff.txt"; then
  echo "OK: daihon/state/ の下のファイルの shasum が控えたものと 1 つも変わらない"
else
  echo "FAIL: daihon/state/ の下のファイルの shasum が変わった:" >&2; cat "${WORK}/diff.txt" >&2
  fail=1
fi

exit "${fail}"
