#!/usr/bin/env bash
# daihon-check: view-example/s1-c3
# def-hash: sha256:308bf72f1509be4e361b0e27c4fd904e4197fd8b79c806799c704af1958069be
# 見本の写しを見張ったあと、scripts/view-example.sh --serve --port P で
# ページが 20 秒のうちに返り（session-start と session-handoff がある）、
# 打ったプロセス番号を kill すると 5 秒のうちにつながらなくなることを確かめる。
set -u

ROOT="$(pwd)"

for t in daihon kantoku sakka; do
  command -v "${t}" >/dev/null 2>&1 || { echo "PATH に ${t} がありません（この環境では実行できない）"; exit 77; }
done
command -v python3 >/dev/null 2>&1 || { echo "python3 がありません（この環境では実行できない）"; exit 77; }
command -v curl >/dev/null 2>&1 || { echo "curl がありません（この環境では実行できない）"; exit 77; }

mkdir -p "${ROOT}/.tmp"
W="$(mktemp -d "${ROOT}/.tmp/try-viewex.XXXXXX")" || exit 1
B="$(mktemp -d "${ROOT}/.tmp/try-viewex-target.XXXXXX")" || { rm -rf "${W}"; exit 1; }
pid=""
cleanup() {
  if [ -n "${pid}" ]; then
    kill "${pid}" 2>/dev/null
    kill -9 "${pid}" 2>/dev/null
    wait "${pid}" 2>/dev/null
  fi
  rm -rf "${W}" "${B}"
}
trap cleanup EXIT

mkdir -p "${W}/Daihon/examples" \
  && cp -R scripts "${W}/" \
  && cp -R Daihon/examples/v2 Daihon/examples/sample-project "${W}/Daihon/examples/" \
  || { echo "写しに失敗しました"; exit 1; }

mkdir -p "${B}/release"
for t in daihon kantoku sakka; do
  ln -s "$(command -v "${t}")" "${B}/release/${t}"
done

CARGO_TARGET_DIR="${B}" "${W}/scripts/watch-example.sh" > "${W}/watch-out.txt" 2>&1

P=""
for _ in 1 2 3 4 5; do
  P="$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')"
  [ "${P}" != "8787" ] && break
  P=""
done
[ -n "${P}" ] || { echo "NG: 空いている番号（8787 以外）が取れませんでした"; exit 1; }
echo "port=${P}"

CARGO_TARGET_DIR="${B}" "${W}/scripts/view-example.sh" --serve --port "${P}" > "${W}/serve-out.txt" 2>&1 &
pid=$!

got=0
i=0
while [ "${i}" -lt 20 ]; do
  if curl -s "http://127.0.0.1:${P}/" > "${W}/page.html" 2>/dev/null && [ -s "${W}/page.html" ]; then
    got=1
    break
  fi
  i=$((i + 1))
  sleep 1
done

fail=0
if [ "${got}" -ne 1 ]; then
  echo "NG: 20 秒のうちにページが返りませんでした"
  sed 's/^/  serve-out| /' "${W}/serve-out.txt" | tail -n 20
  fail=1
else
  echo "OK: ページが返りました（${i} 秒待ち）"
  grep -q 'session-start' "${W}/page.html" || { echo "NG: page.html に session-start がありません"; fail=1; }
  grep -q 'session-handoff' "${W}/page.html" || { echo "NG: page.html に session-handoff がありません"; fail=1; }
fi

kill "${pid}" 2>/dev/null
stopped=0
j=0
while [ "${j}" -lt 5 ]; do
  curl -s -o /dev/null "http://127.0.0.1:${P}/"
  c=$?
  if [ "${c}" -ne 0 ]; then
    stopped=1
    echo "OK: kill のあと curl がつながらなくなりました（終了コード ${c}）"
    break
  fi
  j=$((j + 1))
  sleep 1
done
if [ "${stopped}" -ne 1 ]; then
  echo "NG: kill のあと 5 秒たっても curl がつながりました"
  fail=1
fi

exit "${fail}"
