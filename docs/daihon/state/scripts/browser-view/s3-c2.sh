#!/usr/bin/env bash
# daihon-check: browser-view/s3-c2
# def-hash: sha256:f1173692de93ba7e60bfbe22a8fb746b0a54a07172c22369bfd8a6bf3fc4976b
#
# s1-c1・s2-c1・s2-c2・s3-c1 の下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git にコミットし、
# perl で台本を書き換えてコミットし、`daihon view --serve --port 18787` を起動して 1 回 curl で開く）をしてから、
# s3-c2 の操作を踏む:
#   サーバを止めずに `perl -pi -e 's/セッションの名前を後から変える/セッションの名前をあとで付け直す/' daihon/scenarios.md && curl -s --max-time 5 http://127.0.0.1:18787/`
# 確かめること:
#   - 起動し直さなくても（同じサーバのプロセスのまま）、返る HTML に「セッションの名前をあとで付け直す」がある
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH:/usr/sbin:/usr/bin:/bin"
PORT=18787
NEW_TEXT='セッションの名前をあとで付け直す'

for cmd in git daihon perl curl lsof textutil; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "SKIP: $cmd が見つからない" >&2
    exit 77
  fi
done
if [ ! -d "$ROOT/Daihon/examples/v2" ]; then
  echo "SKIP: Daihon/examples/v2 が無い" >&2
  exit 77
fi
if lsof -nP -iTCP:$PORT -sTCP:LISTEN >/dev/null 2>&1; then
  echo "SKIP: ポート $PORT をすでにほかのプロセスが使っている" >&2
  exit 77
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s3-c2.XXXXXX")" || exit 77
SERVER_PID=""
cleanup() {
  if [ -n "$SERVER_PID" ] && kill -0 "$SERVER_PID" 2>/dev/null; then
    kill -INT "$SERVER_PID" 2>/dev/null
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      kill -0 "$SERVER_PID" 2>/dev/null || break
      sleep 0.5
    done
    kill -KILL "$SERVER_PID" 2>/dev/null
    wait "$SERVER_PID" 2>/dev/null
  fi
  rm -rf "$WORK"
}
trap cleanup EXIT
trap 'exit 1' INT TERM

cp -R "$ROOT/Daihon/examples/v2" "$WORK/try-view" || { echo "FAIL: 例のコピーに失敗" >&2; exit 1; }
cd "$WORK/try-view" || exit 1

G="git -c user.name=kantoku -c user.email=kantoku@example.invalid -c commit.gpgsign=false"

# 下ごしらえ（s1-c1）
(
  git init -q &&
  $G add -A &&
  $G commit -qm base &&
  daihon view --out view.html &&
  textutil -convert txt -stdout view.html > view.txt
)
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s1-c1 の daihon view --out view.html と textutil）の終了コードが ${rc}" >&2
  exit 1
fi

# 下ごしらえ（s2-c1、台本の定義どおり）
(
  perl -pi -e 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md &&
  perl -pi -e 's/一覧で確かめる/一覧で名前を確かめる/' daihon/scenarios.md &&
  perl -0pi -e 's/- \x60session-archive\x60.*?\n  - after: session-start\n//s; s/(## 見送り\n)/$1- \x60session-archive\x60 [P3] \@solo-dev: 終わったセッションを片づける\n  - reason: 片づけるほどセッションを溜める人がいない\n/' daihon/scenarios.md &&
  daihon view --out view.html &&
  textutil -convert txt -stdout view.html > view.txt
)
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s2-c1 の perl と daihon view と textutil）の終了コードが ${rc}" >&2
  exit 1
fi

# 下ごしらえ（s2-c2、コミットの名義だけ一時的に与える）
(
  $G add -A &&
  $G commit -qm next &&
  daihon view --out now.html &&
  daihon view --since HEAD~1 --out prev.html &&
  textutil -convert txt -stdout now.html > now.txt &&
  textutil -convert txt -stdout prev.html > prev.txt
)
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s2-c2 の git commit・daihon view・textutil）の終了コードが ${rc}" >&2
  exit 1
fi

# 下ごしらえ（s3-c1）: サーバを起動したままにする（出力は一時ディレクトリに取る）
SERVER_LOG="$WORK/server.log"
daihon view --serve --port $PORT >"$SERVER_LOG" 2>&1 &
SERVER_PID=$!

# 待ち受けが始まるまで待つ（最大 10 秒）
up=0
for _ in $(seq 1 40); do
  if ! kill -0 "$SERVER_PID" 2>/dev/null; then
    break
  fi
  if lsof -nP -a -p "$SERVER_PID" -iTCP:$PORT -sTCP:LISTEN >/dev/null 2>&1; then
    up=1
    break
  fi
  sleep 0.25
done
if [ "$up" -ne 1 ]; then
  echo "FAIL: 下ごしらえ（s3-c1 の daihon view --serve --port ${PORT}）が待ち受けを始めなかった。サーバの出力:" >&2
  cat "$SERVER_LOG" >&2
  exit 1
fi

curl -s --max-time 5 http://127.0.0.1:$PORT/ > served.html
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s3-c1 の curl）の終了コードが ${rc}" >&2
  cat "$SERVER_LOG" >&2
  exit 1
fi

# s3-c2 の操作: サーバを止めずに台本の 1 行を書き換えて、もう一度開く
perl -pi -e 's/セッションの名前を後から変える/セッションの名前をあとで付け直す/' daihon/scenarios.md
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: perl の終了コードが ${rc}" >&2
  exit 1
fi
curl -s --max-time 5 http://127.0.0.1:$PORT/ > "$WORK/after.html"
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: 書き換えたあとの curl の終了コードが ${rc}" >&2
  cat "$SERVER_LOG" >&2
  exit 1
fi

fail=0

# 起動し直していない: 最初に起動したサーバのプロセスがそのまま待ち受けている
if kill -0 "$SERVER_PID" 2>/dev/null && lsof -nP -a -p "$SERVER_PID" -iTCP:$PORT -sTCP:LISTEN >/dev/null 2>&1; then
  echo "OK: 最初に起動したサーバ（同じプロセス）のまま待ち受けている"
else
  echo "FAIL: 最初に起動したサーバのプロセスが待ち受けていない" >&2; fail=1
fi

# 返る HTML に書き換えた文言がある
if grep -qF "$NEW_TEXT" "$WORK/after.html"; then
  echo "OK: 返る HTML に「${NEW_TEXT}」がある"
else
  echo "FAIL: 返る HTML に「${NEW_TEXT}」が無い" >&2; fail=1
fi

exit "$fail"
