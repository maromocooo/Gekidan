#!/usr/bin/env bash
# daihon-check: stuck-notify/s2-c4
# def-hash: sha256:4487eb824c32784cc3ec9c902787410e6ccb95dd533910f455710f402cbe184b
# s2-c1・s2-c2 の準備と 2 回の見張りで詰まりの知らせを出してから、3 回目の見張りで
# notifications.jsonl の行の数が変わらないことを確かめる。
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
if [ ! -f .kantoku/notifications.jsonl ]; then
  echo "NG: 2 回目の見張りのあとに .kantoku/notifications.jsonl がない（前提の s2-c2 が成り立たない）"
  exit 1
fi

# s2-c4: 行の数を控えて、3 回目の見張りをして、もう一度数える
before="$(wc -l < .kantoku/notifications.jsonl | tr -d '[:space:]')"
PATH="${fake}:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model > "${d}/watch3.txt" 2>&1
cat "${d}/watch3.txt"
if [ ! -f .kantoku/notifications.jsonl ]; then
  echo "NG: 3 回目の見張りのあとに .kantoku/notifications.jsonl がなくなった"
  exit 1
fi
after="$(wc -l < .kantoku/notifications.jsonl | tr -d '[:space:]')"
echo "行の数: 前 ${before} / 後 ${after}"

if [ "${before}" != "${after}" ]; then
  echo "NG: 3 回目の見張りで notifications.jsonl の行の数が変わった（${before} → ${after}）"
  exit 1
fi
exit 0
