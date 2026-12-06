#!/usr/bin/env bash
# daihon-check: stuck-notify/s2-c2
# def-hash: sha256:cdd3404c6e059c9f987a54500b598f16348636582ea1c0a8fcdbb698d76cd7d0
# s2-c1 の準備と 1 回目の見張りをしてから、2 回目の見張りで詰まりの知らせが出るかを確かめる。
# 定義の `sleep 70` は、置く前の時間の上限（60 秒）に収まらないので、待つかわりに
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
t1="$(jq -r '.checks["s1-c1"].result.at // empty' "${state}")"
if [ -z "${t1}" ] || [ "$(jq -r '.checks["s1-c1"].result.state' "${state}")" != "failed" ]; then
  echo "NG: 1 回目の見張りで s1-c1 が落ちた記録がない（前提の s2-c1 が成り立たない）"
  exit 1
fi

# sleep 70 のかわり: 1 回目の見張りの記録の日時を 75 秒前にする
back="$(perl -MPOSIX -e 'my $s = strftime("%Y-%m-%dT%H:%M:%S%z", localtime(time - 75)); $s =~ s/(\d\d)(\d\d)$/$1:$2/; print $s')"
T1="${t1}" BACK="${back}" perl -pi -e 's/"at": "\Q$ENV{T1}\E"/"at": "$ENV{BACK}"/g' "${state}"

# 2 回目の見張り（s2-c2）
PATH="${fake}:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model > "${d}/watch2.txt" 2>&1
cat "${d}/watch2.txt"

ok=0
if ! grep -q '落ち続けているため詰まりの知らせを出した' "${d}/watch2.txt"; then
  echo "NG: 見張りの出力に「落ち続けているため詰まりの知らせを出した」が出ない"
  ok=1
fi

if [ ! -f .kantoku/notifications.jsonl ]; then
  echo "NG: .kantoku/notifications.jsonl ができていない"
  exit 1
fi
cat .kantoku/notifications.jsonl

stuck="$(jq -c 'select(.kind == "stuck")' .kantoku/notifications.jsonl 2>/dev/null)"
if [ -z "${stuck}" ]; then
  echo "NG: notifications.jsonl に kind が stuck の知らせがない"
  exit 1
fi
if ! printf '%s\n' "${stuck}" | jq -e 'select(.body | contains("きっかけ: 1 分たっても解けていない"))' >/dev/null; then
  echo "NG: stuck の知らせのきっかけが「1 分たっても解けていない」ではない"
  ok=1
fi
if ! printf '%s\n' "${stuck}" | jq -e 'select(([.data.attempts[]? | select(.what | startswith("見張り"))] | length) == 2)' >/dev/null; then
  echo "NG: stuck の知らせの試したことに 2 回の見張りの結果が並んでいない"
  ok=1
fi

exit "${ok}"
