#!/usr/bin/env bash
# daihon-check: status-spike-decisions/s1-c2
# def-hash: sha256:71037cab9edc71a2e5d56fbe7506bd9c5c45407c7340a097e6de34534e9d9d9e
# 準備 P をした写しを 2 つ作り、(a) 人の確認に spike: をつなぐ、(b) 選び終えた発見を置く。
# それぞれで daihon status --json の spikes[].decision を確かめる。
set -u

ROOT="$(pwd)"
if ! command -v jq >/dev/null 2>&1; then
  echo "jq がないので確かめられない" >&2
  exit 77
fi
if [ ! -x "${ROOT}/.tools/bin/daihon" ]; then
  echo "NG: ${ROOT}/.tools/bin/daihon がない"
  exit 1
fi
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "NG: Daihon/examples/v2 がない"
  exit 1
fi

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

prep() {
  local w="$1"
  cp -R "${ROOT}/Daihon/examples/v2" "${w}" || return 1
  local f="${w}/daihon/spikes/global-hotkey.md"
  awk 'BEGIN{n=0} /^---[[:space:]]*$/{n++} { if (n==1 && $0 ~ /^deadline:/) { print "deadline: 2000-01-01" } else { print } }' "${f}" > "${f}.new" && mv "${f}.new" "${f}" || return 1
  awk 'BEGIN{n=0} /^---[[:space:]]*$/{n++} { if (n==1 && $0 ~ /^id:/) { print "id: notify-permission-b" } else { print } }' \
    "${w}/daihon/spikes/notify-permission.md" > "${w}/daihon/spikes/notify-permission-b.md" || return 1
  jq '.spike="notify-permission-b" | .result="no_go" | del(.conditions) | .criteria.p1="unmet"' \
    "${w}/daihon/state/spikes/notify-permission.json" > "${w}/daihon/state/spikes/notify-permission-b.json" || return 1
}

prep "${D}/a" || { echo "NG: (a) の準備 P に失敗した"; exit 1; }
prep "${D}/b" || { echo "NG: (b) の準備 P に失敗した"; exit 1; }

# (a) done-notify.md の s1-c1 の補助行の最後（  - title: の直後）に spike: を足す
fa="${D}/a/daihon/scenarios/done-notify.md"
awk '
  { print }
  /s1-c1:/ && /^- \[manual/ { ins=1; next }
  ins==1 && /^  - title:/ { print "  - spike: notify-permission"; ins=2; next }
  ins==1 && !/^  - / { ins=0 }
' "${fa}" > "${fa}.new" && mv "${fa}.new" "${fa}"
if ! grep -q '^  - spike: notify-permission$' "${fa}"; then
  echo "NG: (a) の done-notify.md に spike: の行を足せなかった"
  exit 1
fi

# (b) 選び終えた 2 つの発見を置く
fd="${D}/b/daihon/state/findings"
mkdir -p "${fd}"
cat > "${fd}/f-20261211-pick-1.json" <<'JSON'
{"daihon":2,"id":"f-20261211-pick-1","at":"2026-12-11T09:00:00+09:00","from":"human","kind":"other","summary":"続け方を選んだ","spike":"notify-permission","choice":"done-notify を見送る","spike_result":"2026-12-01T15:00:00+09:00"}
JSON
cat > "${fd}/f-20261211-pick-2.json" <<'JSON'
{"daihon":2,"id":"f-20261211-pick-2","at":"2026-12-11T09:01:00+09:00","from":"human","kind":"other","summary":"期限を延ばす","spike":"global-hotkey","choice":"期限を延ばす","spike_result":"deadline:2000-01-01"}
JSON

fail=0
for x in a b; do
  ( cd "${D}/${x}" && PATH="${ROOT}/.tools/bin:${PATH}" daihon status --json > "${D}/${x}.json" 2> "${D}/${x}.err" )
  code=$?
  if ! jq -e '.spikes' "${D}/${x}.json" >/dev/null 2>&1; then
    echo "NG: (${x}) の daihon status --json が JSON の spikes を出さない（exit=${code}）: $(head -c 300 "${D}/${x}.err" | tr '\n' ' ')"
    exit 1
  fi
done

# decision を取り出す。キーが無ければ "MISSING"
dec() {
  jq -r --arg id "$2" '
    [.spikes[] | select(.id == $id)] as $s
    | if ($s | length) == 0 then "NOSPIKE"
      elif ($s[0] | has("decision")) | not then "MISSING"
      elif $s[0].decision == null then "null"
      else ($s[0].decision | tostring) end' "${D}/$1.json"
}

expect() {
  local x="$1" id="$2" want="$3" got
  got="$(dec "${x}" "${id}")"
  if [ "${got}" != "${want}" ]; then
    echo "NG: (${x}) の ${id} の decision が ${want} でなく ${got}"
    fail=1
  fi
}

expect a notify-permission null
expect a global-hotkey overdue
expect a notify-permission-b no_go
expect b notify-permission null
expect b global-hotkey null
expect b notify-permission-b no_go

exit "${fail}"
