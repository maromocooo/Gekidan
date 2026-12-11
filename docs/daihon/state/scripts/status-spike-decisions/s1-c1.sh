#!/usr/bin/env bash
# daihon-check: status-spike-decisions/s1-c1
# def-hash: sha256:16a9d02e2f6567ad1511f57b25c3d5baae7c5156c0661ec3da5c9b76a10e522a
# 準備 P をした見本の写しで daihon status --json の spikes[].decision を確かめる
set -u

ROOT="$(pwd)"
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので確かめられない" >&2
  exit 77
fi
if [ ! -x "${ROOT}/.tools/bin/daihon" ]; then
  echo "NG: ${ROOT}/.tools/bin/daihon が無い（ビルドされていない）"
  exit 1
fi

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

cp -R Daihon/examples/v2 "${D}/a" || { echo "NG: 見本を写せない"; exit 1; }
S="${D}/a/daihon/spikes"
ST="${D}/a/daihon/state/spikes"

# 準備 P: global-hotkey の期限を過去にする
sed 's/^deadline:.*/deadline: 2000-01-01/' "${S}/global-hotkey.md" > "${D}/gh.md" \
  && mv "${D}/gh.md" "${S}/global-hotkey.md" || { echo "NG: global-hotkey.md の期限を書き換えられない"; exit 1; }
grep -q '^deadline: 2000-01-01$' "${S}/global-hotkey.md" || { echo "NG: global-hotkey.md の deadline 行が見つからない"; exit 1; }

# 準備 P: notify-permission を notify-permission-b に写す
sed 's/^id: notify-permission$/id: notify-permission-b/' "${S}/notify-permission.md" > "${S}/notify-permission-b.md" \
  || { echo "NG: notify-permission-b.md を作れない"; exit 1; }
grep -q '^id: notify-permission-b$' "${S}/notify-permission-b.md" || { echo "NG: notify-permission-b.md の id 行を書き換えられない"; exit 1; }
jq '.spike="notify-permission-b" | .result="no_go" | del(.conditions) | .criteria.p1="unmet"' \
  "${ST}/notify-permission.json" > "${ST}/notify-permission-b.json" \
  || { echo "NG: notify-permission-b.json を作れない"; exit 1; }

cd "${D}/a" || { echo "NG: 写しに移れない"; exit 1; }
PATH="${ROOT}/.tools/bin:${PATH}" daihon status --json > "${D}/s1.json"
code=$?
echo "exit=${code}"
if [ "${code}" -ne 0 ]; then
  echo "NG: daihon status --json の終了コードが ${code}（期待は 0）"
  exit 1
fi

want='[{"id":"global-hotkey","decision":"overdue"},{"id":"notify-permission","decision":"conditional"},{"id":"notify-permission-b","decision":"no_go"}]'
got="$(jq -c '[.spikes[] | {id, decision}] | sort_by(.id)' "${D}/s1.json" 2>&1)"
if [ "${got}" != "${want}" ]; then
  missing="$(jq -r '[.spikes[] | select(has("decision") | not) | .id] | join(",")' "${D}/s1.json" 2>/dev/null)"
  if [ -n "${missing}" ]; then
    echo "NG: spikes に decision キーが無い（${missing}）。得た値: ${got}"
  else
    echo "NG: spikes の id と decision が期待と違う: ${got}"
  fi
  exit 1
fi
echo "ok: ${got}"
exit 0
