#!/usr/bin/env bash
# daihon-check: fix-stop-on-script/s2-c2
# def-hash: sha256:46000d19fb846612d048ed1d5b7826a61ee6252eddc6efaad9963170d6bfcae7
# s2-c1 と同じ準備（偽の開発役が原因を台本と報告する）で kantoku fix を回したあと、
# .kantoku/notifications.jsonl に詰まりの知らせ（kind: stuck）が 1 つあり、本文に session-handoff・
# 開発役が台本の側と報告したこと・開発役の報告の文・sakka consult --finding <id> があること、
# Sakka への発見（kind: stuck）が 1 つあり、要約か詳しい説明に台本の側の報告と報告の文があることを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

root="$(pwd)"
src="${root}/Daihon/examples/v2"
sample="${root}/Daihon/examples/sample-project"
if ! command -v kantoku >/dev/null 2>&1; then echo "kantoku が見つからない"; exit 77; fi
if ! command -v git >/dev/null 2>&1; then echo "git が見つからない"; exit 77; fi
if ! command -v jq >/dev/null 2>&1; then echo "jq が見つからない"; exit 77; fi
if [ ! -d "${src}" ]; then echo "Daihon/examples/v2 が見つからない"; exit 77; fi
if [ ! -d "${sample}" ]; then echo "Daihon/examples/sample-project が見つからない"; exit 77; fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 偽の開発役（s2-c1 と同じ）: 呼ばれるたびに calls に 1 行足し、製品は変えず、要約と原因の行を出す
tools="${d}/try-fixstop-tools"
mkdir -p "${tools}" || exit 1
cat > "${tools}/worker.sh" <<'WORKER'
#!/bin/sh
dir="$(cd "$(dirname "$0")" && pwd)"
echo "called" >> "${dir}/calls"
echo "KANTOKU_SUMMARY: s2-c1 の期待が試験台の sample-cli と食い違う"
case "${FAKE_CAUSE:-}" in
  product) echo "KANTOKU_CAUSE: 製品" ;;
  none) ;;
  *) echo "KANTOKU_CAUSE: 台本" ;;
esac
WORKER

w="${d}/try-fixstop2"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || exit 1

PATH="${sample}:${PATH}" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 3 \
  --worker "cmd:sh ${tools}/worker.sh" >"${d}/out" 2>&1
echo "kantoku fix: exit=$?"
tail -n 5 "${d}/out"

fail=0
ng() { echo "NG: $1"; fail=1; }

msg='s2-c1 の期待が試験台の sample-cli と食い違う'
# 開発役が台本の側と報告したこと（同じ行に「開発役」「台本の側」「報告」）
script_re='開発役.*台本の側.*報告'

# ---- 1. notifications.jsonl ----
nf=".kantoku/notifications.jsonl"
echo "--- cat ${nf}"
if [ -f "${nf}" ]; then
  cat "${nf}"
  # kind が stuck の知らせの本文を 1 つずつ取り出し、条件をすべて満たすものを数える
  n=0
  total=0
  while IFS= read -r line; do
    [ -n "${line}" ] || continue
    kind="$(printf '%s\n' "${line}" | jq -r '.kind // empty' 2>/dev/null)"
    [ "${kind}" = "stuck" ] || continue
    total=$((total + 1))
    body="$(printf '%s\n' "${line}" | jq -r '.body // tostring' 2>/dev/null)"
    ok=1
    printf '%s\n' "${body}" | grep -q 'session-handoff' || ok=0
    printf '%s\n' "${body}" | grep -qE "${script_re}" || ok=0
    printf '%s\n' "${body}" | grep -qF -- "${msg}" || ok=0
    printf '%s\n' "${body}" | grep -qE 'sakka consult --finding [^[:space:]]+' || ok=0
    [ "${ok}" -eq 1 ] && n=$((n + 1))
  done < "${nf}"
  echo "stuck の知らせ=${total}、条件をすべて満たす知らせ=${n}"
  [ "${n}" -eq 1 ] \
    || ng "kind が stuck で、本文に session-handoff・開発役が台本の側と報告したこと・「${msg}」・sakka consult --finding <id> がある知らせが 1 つではない（${n} 個）"
else
  ng "${nf} が無い"
fi

# ---- 2. findings ----
set -- daihon/state/findings/*.json
if [ ! -f "$1" ]; then
  ng "daihon/state/findings/*.json が無い"
else
  echo "--- jq（発見）"
  jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | "\(.id) \(.summary) \(.detail // "")"' "$@"
  # 発見は 1 つ（detail に改行が入るので、出力の行数ではなく選ばれた発見の数で数える）
  cnt="$(jq -c 'select(.kind == "stuck" and .scenario == "session-handoff") | .id' "$@" | wc -l | tr -d ' ')"
  echo "選ばれた発見=${cnt}"
  if [ "${cnt}" != "1" ]; then
    ng "kind が stuck で scenario が session-handoff の発見が 1 つではない（${cnt} 個）"
  else
    sd="$(jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | "\(.summary // "")\n\(.detail // "")"' "$@")"
    printf '%s\n' "${sd}" | grep -qE "${script_re}" \
      || ng "発見の要約・詳しい説明に、開発役が台本の側と報告したことが無い"
    printf '%s\n' "${sd}" | grep -qF -- "${msg}" \
      || ng "発見の要約・詳しい説明に「${msg}」が無い"
  fi
fi

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: 詰まりの知らせが 1 つ・発見が 1 つあり、台本の側の報告・報告の文・sakka consult --finding <id> が入っている"
exit 0
