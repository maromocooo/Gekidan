#!/usr/bin/env bash
# daihon-check: browser-view/s3-c1
# def-hash: sha256:c6da7c9d929990b75637738286182ca17de2776679ed95e778026cf7254c3c72
# 下ごしらえ（s1-c1 の見本の写しと commit、s2-c1 の台本の書き換え）のあと、
# `daihon view --serve --port 18787` を起動したまま curl でページを取り、lsof で待ち受けを見る。
# 確かめること: 起動時の出力に http://127.0.0.1:18787/ と ssh -N -L の打ち方、served.html に session-rename、
# 待ち受けは 127.0.0.1:18787 の 1 行だけ（*:18787 も LAN の IP も無い）
set -u

if [ "$(uname -s)" != Darwin ]; then
  echo "lsof の出力の読み方が macOS 向けなので、macOS 以外では実行できない" >&2
  exit 77
fi
PATH="${PATH}:/usr/sbin:/usr/bin:/bin"
if ! command -v daihon >/dev/null 2>&1; then
  if [ -x "${HOME}/Gekidan/.tools/bin/daihon" ]; then
    PATH="${HOME}/Gekidan/.tools/bin:${PATH}"
  else
    echo "daihon が見つからないので実行できない" >&2
    exit 77
  fi
fi
for c in git perl curl lsof; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が無いので実行できない" >&2; exit 77; }
done
[ -d "Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無いので実行できない" >&2; exit 77; }

PORT=18787
if lsof -nP -iTCP:${PORT} -sTCP:LISTEN >/dev/null 2>&1; then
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

# git の名義が無い環境でも commit できるようにする（あるときはそのまま）
if [ -z "$(git config user.email 2>/dev/null)" ]; then
  export GIT_AUTHOR_NAME="kantoku-verify" GIT_AUTHOR_EMAIL="verify@example.invalid"
  export GIT_COMMITTER_NAME="kantoku-verify" GIT_COMMITTER_EMAIL="verify@example.invalid"
fi

# 下ごしらえ（s1-c1 と s2-c1 の台本と状態の書き換え）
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

# s3-c1 の操作: サーバを起動したままにする
daihon view --serve --port ${PORT} > server.log 2>&1 < /dev/null &
SPID=$!

# 待ち受けが始まるまで待つ（最大 10 秒）
up=0
i=0
while [ "${i}" -lt 100 ]; do
  kill -0 "${SPID}" 2>/dev/null || break
  if lsof -nP -a -p "${SPID}" -iTCP:${PORT} -sTCP:LISTEN >/dev/null 2>&1; then up=1; break; fi
  sleep 0.1
  i=$((i+1))
done
if [ "${up}" -ne 1 ]; then
  cat server.log
  echo "NG: daihon view --serve --port ${PORT} が待ち受けを始めなかった"
  exit 1
fi

curl -s --max-time 5 "http://127.0.0.1:${PORT}/" > served.html && lsof -nP -iTCP:${PORT} -sTCP:LISTEN > lsof.txt
code=$?
echo "--- サーバの出力 ---"; cat server.log
echo "--- lsof ---"; cat lsof.txt
if [ "${code}" -ne 0 ]; then
  echo "NG: curl と lsof のコマンドが終了コード ${code} で終わった"
  exit 1
fi
sed -e 's/<[^>]*>/ /g' served.html > served.txt

fail=0
if ! grep -qF "http://127.0.0.1:${PORT}/" server.log; then
  echo "NG: サーバの起動時の出力に http://127.0.0.1:${PORT}/ が無い"; fail=1
fi
if ! grep -qE 'ssh[[:space:]]+-N[[:space:]]+-L' server.log; then
  echo "NG: サーバの起動時の出力に別の Mac から見るときの ssh -N -L の打ち方が無い"; fail=1
fi
if ! grep -qF 'session-rename' served.html; then
  echo "NG: served.html に session-rename が無い"; fail=1
fi

lines="$(grep -v '^COMMAND[[:space:]]' lsof.txt | grep -v '^[[:space:]]*$')"
n="$(printf '%s\n' "${lines}" | grep -c .)"
if [ "${n}" -ne 1 ] || ! printf '%s\n' "${lines}" | grep -qF "127.0.0.1:${PORT} "; then
  echo "NG: 待ち受けが 127.0.0.1:${PORT} の 1 行だけになっていない（${n} 行）"; fail=1
fi
if printf '%s\n' "${lines}" | grep -qF "*:${PORT}"; then
  echo "NG: *:${PORT} で待ち受けている"; fail=1
fi
other="$(printf '%s\n' "${lines}" | grep -oE '(\[[^]]*\]|[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+):'"${PORT}" | grep -vxF "127.0.0.1:${PORT}")"
if [ -n "${other}" ]; then
  echo "NG: 127.0.0.1 以外のアドレスで待ち受けている: $(printf '%s ' ${other})"; fail=1
fi

[ "${fail}" -eq 0 ] && echo "OK: 起動時の出力に URL と ssh -N -L、served.html に session-rename、待ち受けは 127.0.0.1:${PORT} の 1 行だけ"
exit "${fail}"
