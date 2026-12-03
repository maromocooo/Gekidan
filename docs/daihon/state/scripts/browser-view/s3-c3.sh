#!/usr/bin/env bash
# daihon-check: browser-view/s3-c3
# def-hash: sha256:b8c20af18241a19418f5e8f95989e58e952160f22e6a3bc86513a77748039635
#
# s1-c1・s2-c1・s2-c2・s3-c1・s3-c2 の下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git にコミットし、
# perl で台本を書き換えてコミットし、`daihon view --serve --port 18787` を起動して curl で開き、1 行書き換える）をしてから、
# s3-c3 の操作を踏む: `curl -s -o /dev/null -w '%{http_code}' -X POST http://127.0.0.1:18787/`
# 確かめること:
#   - `2` で始まらない番号（例: 405）が出る（サーバが応答した HTTP の番号であること。応答が無い 000 は番号として数えない）
#   - `daihon/state/` の中身が POST の前後で変わっていない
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s3-c3.XXXXXX")" || exit 77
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

# 下ごしらえ（s3-c2）: サーバを止めずに台本の 1 行を書き換えて、もう一度開く
(
  perl -pi -e 's/セッションの名前を後から変える/セッションの名前をあとで付け直す/' daihon/scenarios.md &&
  curl -s --max-time 5 http://127.0.0.1:$PORT/ > "$WORK/after.html"
)
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s3-c2 の perl と curl）の終了コードが ${rc}" >&2
  cat "$SERVER_LOG" >&2
  exit 1
fi

# POST の前の daihon/state/ を写しておく
STATE_BEFORE="$WORK/state-before"
had_state=0
if [ -e daihon/state ]; then
  had_state=1
  cp -Rp daihon/state "$STATE_BEFORE" || { echo "FAIL: daihon/state/ の写しに失敗" >&2; exit 1; }
fi

# s3-c3 の操作
code="$(curl -s -o /dev/null -w '%{http_code}' -X POST http://127.0.0.1:$PORT/)"
echo "POST の応答: ${code}"

fail=0

if [ -z "$code" ] || [ "$code" = "000" ]; then
  echo "FAIL: POST に HTTP の応答が無い（${code:-空}）" >&2; fail=1
elif [ "${code#2}" != "$code" ]; then
  echo "FAIL: POST の応答が 2 で始まる（${code}）" >&2; fail=1
else
  echo "OK: POST の応答は 2 で始まらない番号（${code}）"
fi

if [ "$had_state" -eq 1 ]; then
  if [ ! -e daihon/state ]; then
    echo "FAIL: POST のあと daihon/state/ が無くなった" >&2; fail=1
  elif diff -r "$STATE_BEFORE" daihon/state >"$WORK/state.diff" 2>&1; then
    echo "OK: daihon/state/ の中身が変わっていない"
  else
    echo "FAIL: daihon/state/ の中身が変わった:" >&2; cat "$WORK/state.diff" >&2; fail=1
  fi
else
  if [ -e daihon/state ]; then
    echo "FAIL: POST のあと daihon/state/ ができた" >&2; fail=1
  else
    echo "OK: daihon/state/ は前後とも無く、変わっていない"
  fi
fi

exit "$fail"
