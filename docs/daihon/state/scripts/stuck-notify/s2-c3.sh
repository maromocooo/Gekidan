#!/usr/bin/env bash
# daihon-check: stuck-notify/s2-c3
# def-hash: sha256:1b2e83ffa8f00a336fd9f9bf3cecc15422d70eb3e0cacefcb350691f5233c30f
# s2-c1・s2-c2 の準備と 2 回の見張りをしてから、できた発見 f-…-session-start-stuck-1.json を確かめる。
# 定義の `sleep 70`（s2-c2）は、置く前の時間の上限（60 秒）に収まらないので、待つかわりに
# 1 回目の見張りの記録の日時を 75 秒前に書き換える（一時フォルダの写しの中だけ）。
# 試験台の写しと偽の sample-cli は毎回新しい一時フォルダに作る。
set -u

export PATH="$HOME/Gekidan/.tools/bin:$HOME/.cargo/bin:$PATH"
src="$HOME/Gekidan/Daihon/examples/v2"
command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない"; exit 77; }
command -v perl >/dev/null 2>&1 || { echo "perl が見つからない"; exit 77; }
[ -d "${src}" ] || { echo "試験台の原本 Daihon/examples/v2 がない"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
repo="${d}/try-stuck"
fake="${d}/fake-bin"

# s2-c1 の準備
cp -R "${src}" "${repo}" || { echo "NG: 試験台を写せない"; exit 1; }
cd "${repo}" || exit 1
git init -q && git add -A \
  && git -c user.name=kantoku -c user.email=kantoku@example.invalid commit -qm base \
  || { echo "NG: 写しで git の初期化ができない"; exit 1; }
mkdir -p .kantoku "${fake}"
printf '%s\n' '{"stuck": {"enabled": true, "unresolved_minutes": 1}}' > .kantoku/notices.json
printf '#!/bin/sh\nexit 1\n' > "${fake}/sample-cli"
chmod +x "${fake}/sample-cli"

# 1 回目の見張り（s2-c1）
PATH="${fake}:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model > "${d}/watch1.txt" 2>&1
state="daihon/state/scenarios/session-start.json"
t1="$(jq -r '.checks["s1-c1"].result.at // empty' "${state}" 2>/dev/null)"
if [ -z "${t1}" ]; then
  echo "NG: 1 回目の見張りで s1-c1 の記録がない（前提の s2-c1 が成り立たない）"
  exit 1
fi

# sleep 70 のかわり: 1 回目の見張りの記録の日時を 75 秒前にする
back="$(perl -MPOSIX -e 'my $s = strftime("%Y-%m-%dT%H:%M:%S%z", localtime(time - 75)); $s =~ s/(\d\d)(\d\d)$/$1:$2/; print $s')"
T1="${t1}" BACK="${back}" perl -pi -e 's/"at": "\Q$ENV{T1}\E"/"at": "$ENV{BACK}"/g' "${state}"

# 2 回目の見張り（s2-c2）
PATH="${fake}:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model > "${d}/watch2.txt" 2>&1

# s2-c3: ls daihon/state/findings と、できた f-…-session-start-stuck-1.json を読む
ls daihon/state/findings
f=""
for x in daihon/state/findings/f-*-session-start-stuck-1.json; do
  [ -f "${x}" ] && { f="${x}"; break; }
done
if [ -z "${f}" ]; then
  echo "NG: daihon/state/findings に f-…-session-start-stuck-1.json ができていない"
  exit 1
fi
cat "${f}"
id="$(basename "${f}" .json)"

ok=0
from="$(jq -r '.from // empty' "${f}")"
kind="$(jq -r '.kind // empty' "${f}")"
if [ "${from}" != "watcher" ]; then
  echo "NG: 発見の from が watcher ではない（${from}）"
  ok=1
fi
if [ "${kind}" != "stuck" ]; then
  echo "NG: 発見の kind が stuck ではない（${kind}）"
  ok=1
fi

jq -r '.detail // empty' "${f}" > "${d}/detail.txt"
if [ ! -f .kantoku/notifications.jsonl ]; then
  echo "NG: .kantoku/notifications.jsonl がなく、知らせの本文と比べられない"
  exit 1
fi
jq -r 'select(.kind == "stuck") | .body' .kantoku/notifications.jsonl > "${d}/body.txt" 2>/dev/null
if [ ! -s "${d}/body.txt" ]; then
  echo "NG: notifications.jsonl に kind が stuck の知らせがなく、本文と比べられない"
  ok=1
elif ! cmp -s "${d}/body.txt" "${d}/detail.txt"; then
  echo "NG: 発見の detail が知らせの本文と同じではない"
  ok=1
fi

last="$(grep -v '^[[:space:]]*$' "${d}/detail.txt" | tail -n 1)"
case "${last}" in
  *"sakka consult --finding ${id}") : ;;
  *)
    echo "NG: detail の最後が sakka consult --finding ${id} ではない（${last}）"
    ok=1
    ;;
esac

exit "${ok}"
