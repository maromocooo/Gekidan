#!/usr/bin/env bash
# daihon-check: browser-view/s3-c2
# def-hash: sha256:9f1ba70ada78493a802b5d5d440da81a638eb5843ea411907563520a05abfdac
# 下ごしらえ（s1-c1 の見本の写しと commit、s2-c1 の台本の書き換え、s3-c1 の `daihon view --serve --port 18787` の起動）のあと、
# サーバを止めずに台本の session-rename の説明を書き換え、curl でページを取り直す。
# 確かめること: 起動し直さなくても（同じサーバのプロセスのまま）、返る HTML に「セッションの名前をあとで付け直す」がある
set -u

if [ "$(uname -s)" != Darwin ]; then
  echo "lsof で待ち受けを確かめる書き方が macOS 向けなので、macOS 以外では実行できない" >&2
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
NEW_TEXT='セッションの名前をあとで付け直す'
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

# 下ごしらえ（s3-c1）: サーバを起動したままにする
daihon view --serve --port ${PORT} > server.log 2>&1 < /dev/null &
SPID=$!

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
  echo "NG: 下ごしらえの daihon view --serve --port ${PORT} が待ち受けを始めなかった"
  exit 1
fi
if ! curl -s --max-time 5 "http://127.0.0.1:${PORT}/" > served.html; then
  cat server.log
  echo "NG: 下ごしらえの 1 回目の curl が失敗した"
  exit 1
fi

# s3-c2 の操作: サーバを止めずに台本を書き換えて、もう一度取る
perl -pi -e 's/セッションの名前を後から変える/セッションの名前をあとで付け直す/' daihon/scenarios.md && curl -s --max-time 5 "http://127.0.0.1:${PORT}/" > after.html
code=$?
if [ "${code}" -ne 0 ]; then
  cat server.log
  echo "NG: perl と curl のコマンドが終了コード ${code} で終わった"
  exit 1
fi
sed -e 's/<[^>]*>/ /g' after.html > after.txt

fail=0
if ! kill -0 "${SPID}" 2>/dev/null || ! lsof -nP -a -p "${SPID}" -iTCP:${PORT} -sTCP:LISTEN >/dev/null 2>&1; then
  echo "NG: 最初に起動したサーバのプロセスのままで待ち受けていない（起動し直さずに確かめられない）"; fail=1
fi
if ! grep -qF "${NEW_TEXT}" after.html; then
  echo "NG: 書き換えたあとに返る HTML に「${NEW_TEXT}」が無い"; fail=1
fi

[ "${fail}" -eq 0 ] && echo "OK: 起動し直さずに、返る HTML に「${NEW_TEXT}」がある"
exit "${fail}"
