#!/usr/bin/env bash
# daihon-check: fix-stop-on-script/s2-c3
# def-hash: sha256:49d50e9db096639d89418cdbd3ec4e60a51518942d39e1514a51505c61c9e632
# s2-c1 と同じ準備（偽の開発役が原因を台本と報告する）で kantoku fix を回して止めたあと、
# --scenario を付けない kantoku fix --dry-run が session-handoff を選ばず、選ばなかった理由として
# Sakka の仕分け待ちと s2-c2 の発見（kind: stuck）の id を出すこと、
# kantoku fix --queue に session-handoff が出ないことを確かめる。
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

# s2-c1: 開発役が「台本」と報告して止まる
PATH="${sample}:${PATH}" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 3 \
  --worker "cmd:sh ${tools}/worker.sh" >"${d}/out1" 2>&1
echo "kantoku fix（s2-c1）: exit=$?"
tail -n 3 "${d}/out1"

fail=0
ng() { echo "NG: $1"; fail=1; }

# s2-c2 の発見の id
fid=""
set -- daihon/state/findings/*.json
if [ -f "$1" ]; then
  fid="$(jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | .id' "$@" | head -n 1)"
fi
echo "s2-c2 の発見の id: ${fid}"
if [ -z "${fid}" ]; then
  echo "NG: s2-c2 の発見（kind: stuck、scenario: session-handoff）が置かれていない"
  exit 1
fi

# ---- 1. --scenario を付けない kantoku fix --dry-run ----
count_tasks() { ls .kantoku/tasks/*-session-handoff.md 2>/dev/null | wc -l | tr -d ' '; }
before="$(count_tasks)"
KANTOKU_WORKER=none kantoku fix --root . --dry-run >"${d}/out2" 2>&1
code2=$?
after="$(count_tasks)"
echo "--- kantoku fix --dry-run: exit=${code2}"
cat "${d}/out2"

# 選ばなかった（選んだと出ず、session-handoff のタスクも起票されていない）
if grep -qE 'session-handoff を選びました' "${d}/out2"; then
  ng "kantoku fix が session-handoff を選んだと出た"
fi
if [ "${after}" -gt "${before}" ]; then
  ng "session-handoff のタスクが起票された（${before} → ${after}）。session-handoff が選ばれている"
fi
# 選ばなかった理由: Sakka の仕分け待ちと発見の id（session-handoff について述べた同じ行に）
reason_lines="$(grep -F 'session-handoff' "${d}/out2" | grep -F -- "${fid}" | grep -E '仕分け待ち')"
if [ -z "${reason_lines}" ]; then
  ng "session-handoff を選ばなかった理由として、Sakka の仕分け待ちと発見の id（${fid}）が出ていない"
elif ! printf '%s\n' "${reason_lines}" | grep -qE 'Sakka'; then
  ng "選ばなかった理由に Sakka の仕分け待ちであることが出ていない"
fi

# ---- 2. kantoku fix --queue ----
kantoku fix --root . --queue >"${d}/out3" 2>&1
code3=$?
echo "--- kantoku fix --queue: exit=${code3}"
cat "${d}/out3"
if [ "${code3}" -ne 0 ]; then
  ng "kantoku fix --queue が終了コード ${code3} で終わった"
elif grep -qF 'session-handoff' "${d}/out3"; then
  ng "kantoku fix --queue に session-handoff が出た"
fi

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: session-handoff は選ばれず、理由に Sakka の仕分け待ちと発見 ${fid} が出た。--queue に session-handoff は出ない"
exit 0
