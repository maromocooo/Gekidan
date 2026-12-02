#!/usr/bin/env bash
# daihon-check: browser-view/s3-c1
# def-hash: sha256:a39f654eb0c8880a61f5a76e4243a1f4a2ed4d38bc8fc7924a722188676e7443
#
# s1-c1・s2-c1・s2-c2 の下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git にコミットし、
# perl で台本を書き換えてコミット）をしてから、s3-c1 の操作を踏む:
#   `daihon view --serve --port 18787` を起動したまま
#   `curl -s --max-time 5 http://127.0.0.1:18787/ > served.html && lsof -nP -iTCP:18787 -sTCP:LISTEN`
# 確かめること:
#   - サーバの起動時の出力に `http://127.0.0.1:18787/` と、別の Mac から見るときの `ssh -N -L` の打ち方が出る
#   - served.html に `session-rename` がある
#   - 待ち受けは `127.0.0.1:18787` の 1 行だけ（`*:18787` も LAN の IP も無い）
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH:/usr/sbin:/usr/bin:/bin"
PORT=18787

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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s3-c1.XXXXXX")" || exit 77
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

# s3-c1 の操作: サーバを起動したままにする（出力は一時ディレクトリに取る）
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
  echo "FAIL: daihon view --serve --port $PORT が待ち受けを始めなかった。サーバの出力:" >&2
  cat "$SERVER_LOG" >&2
  exit 1
fi

curl -s --max-time 5 http://127.0.0.1:$PORT/ > served.html
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: curl の終了コードが ${rc}" >&2
  cat "$SERVER_LOG" >&2
  exit 1
fi
lsof -nP -iTCP:$PORT -sTCP:LISTEN > "$WORK/lsof.txt"
rc=$?
echo "--- サーバの出力 ---"; cat "$SERVER_LOG"
echo "--- lsof ---"; cat "$WORK/lsof.txt"
if [ "$rc" -ne 0 ]; then
  echo "FAIL: lsof の終了コードが ${rc}" >&2
  exit 1
fi

fail=0

# 起動時の出力: URL と ssh -N -L の打ち方
if grep -qF "http://127.0.0.1:$PORT/" "$SERVER_LOG"; then
  echo "OK: 起動時の出力に http://127.0.0.1:$PORT/ がある"
else
  echo "FAIL: 起動時の出力に http://127.0.0.1:$PORT/ が無い" >&2; fail=1
fi
if grep -qE 'ssh[[:space:]]+(.*[[:space:]])?-N[[:space:]]+-L|ssh[[:space:]].*-N[[:space:]].*-L' "$SERVER_LOG" || grep -qF 'ssh -N -L' "$SERVER_LOG"; then
  echo "OK: 起動時の出力に ssh -N -L の打ち方がある"
else
  echo "FAIL: 起動時の出力に別の Mac から見るときの ssh -N -L の打ち方が無い" >&2; fail=1
fi

# served.html に session-rename
if grep -qF 'session-rename' served.html; then
  echo "OK: served.html に session-rename がある"
else
  echo "FAIL: served.html に session-rename が無い" >&2; fail=1
fi

# 待ち受け: 見出しを除いた行が 127.0.0.1:18787 の 1 行だけ
listen_lines="$(grep -v '^COMMAND[[:space:]]' "$WORK/lsof.txt" | grep -v '^[[:space:]]*$')"
n="$(printf '%s\n' "$listen_lines" | grep -c .)"
if [ "$n" -eq 1 ] && printf '%s\n' "$listen_lines" | grep -qF "127.0.0.1:$PORT"; then
  echo "OK: 待ち受けは 127.0.0.1:$PORT の 1 行だけ"
else
  echo "FAIL: 待ち受けが 127.0.0.1:$PORT の 1 行だけになっていない（${n} 行）" >&2; fail=1
fi
if printf '%s\n' "$listen_lines" | grep -qF "*:$PORT"; then
  echo "FAIL: *:$PORT で待ち受けている" >&2; fail=1
fi
other="$(printf '%s\n' "$listen_lines" | grep -oE '(\[[0-9a-fA-F:.%a-z0-9]*\]|[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+):'"$PORT" | grep -vxF "127.0.0.1:$PORT")"
if [ -n "$other" ]; then
  echo "FAIL: 127.0.0.1 以外のアドレスで待ち受けている: $(printf '%s ' $other)" >&2; fail=1
fi

exit "$fail"
