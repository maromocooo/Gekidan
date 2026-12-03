#!/usr/bin/env bash
# daihon-check: fix-stop-on-script/s5-c2
# def-hash: sha256:0d053fea06a968e7b7a3981a5e5efc255f39f8c977a356b3eb457feb07241548
# s5-c1 と同じ準備（[declined] で戻ったあと、また「台本」と報告されて止まる）のあと、
# 新しいほうの発見（at が後のもの）を [declined] と仕分けて、daihon validate がエラー 0 件、
# kantoku fix --queue に session-handoff が出ないこと、--scenario を付けない kantoku fix --dry-run が
# session-handoff を選ばず、選ばなかった理由としてオーナーの判断待ちと新しいほうの発見の id を出すことを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

root="$(pwd)"
src="${root}/Daihon/examples/v2"
sample="${root}/Daihon/examples/sample-project"
for c in kantoku daihon git jq; do
  if ! command -v "${c}" >/dev/null 2>&1; then echo "${c} が見つからない"; exit 77; fi
done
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

w="${d}/try-fixstop7"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || exit 1

# ---- 準備（s4-c1 と同じ）: 開発役が「台本」と報告して止まり、Sakka が [declined] と仕分ける ----
PATH="${sample}:${PATH}" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 3 \
  --worker "cmd:sh ${tools}/worker.sh" >"${d}/out1" 2>&1
echo "kantoku fix（s2-c1 と同じ）: exit=$?"
tail -n 3 "${d}/out1"

prev=""
set -- daihon/state/findings/*.json
if [ -f "$1" ]; then
  prev="$(jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | .id' "$@" | head -n 1)"
fi
echo "前の発見の id: ${prev}"
if [ -z "${prev}" ]; then
  echo "NG: 準備で発見（kind: stuck、scenario: session-handoff）が置かれていない"
  exit 1
fi
printf -- '- \x60%s\x60 [declined]: 台本の側ではない。s2-c1 の期待どおりに handoff を作れば通る\n' "${prev}" >> daihon/triage.md

# ---- s5-c1: 数を消して、--scenario を付けずに回す（また「台本」と報告されて止まる） ----
rm -f "${tools}/calls"
PATH="${sample}:${PATH}" kantoku fix --root . --yes --no-model --max-retries 3 \
  --worker "cmd:sh ${tools}/worker.sh" >"${d}/out2" 2>&1
echo "kantoku fix（s5-c1）: exit=$?"
tail -n 3 "${d}/out2"

# s5-c1 で置かれた 2 つの発見のうち新しいほう（at が後のもの）の id
set -- daihon/state/findings/*.json
id=""
nk=0
if [ -f "$1" ]; then
  nk="$(jq -s '[.[] | select(.kind == "stuck" and .scenario == "session-handoff")] | length' "$@")"
  id="$(jq -rs '[.[] | select(.kind == "stuck" and .scenario == "session-handoff")] | sort_by(.at) | last | .id // ""' "$@")"
fi
echo "stuck の発見の数: ${nk} / 新しいほうの id: ${id}"
if [ "${nk}" != "2" ] || [ -z "${id}" ] || [ "${id}" = "${prev}" ]; then
  echo "NG: 準備（s5-c1）で 2 つ目の発見（kind: stuck、scenario: session-handoff）が置かれていない"
  exit 1
fi

# ---- s5-c2: 新しいほうの発見を [declined] と仕分ける ----
printf -- '- \x60%s\x60 [declined]: 台本の側ではない\n' "${id}" >> daihon/triage.md

fail=0
ng() { echo "NG: $1"; fail=1; }

# 1. daihon validate はエラー 0 件
daihon validate >"${d}/out3" 2>&1
code3=$?
echo "--- daihon validate: exit=${code3}"
cat "${d}/out3"
if [ "${code3}" -ne 0 ]; then
  ng "daihon validate が終了コード ${code3} で終わった（エラーがある）"
elif ! grep -qF 'エラー 0 件' "${d}/out3"; then
  ng "daihon validate の出力に「エラー 0 件」がない"
fi

# 2. kantoku fix --queue に session-handoff は出ない
kantoku fix --root . --queue >"${d}/out4" 2>&1
code4=$?
echo "--- kantoku fix --queue: exit=${code4}"
cat "${d}/out4"
if [ "${code4}" -ne 0 ]; then
  ng "kantoku fix --queue が終了コード ${code4} で終わった"
elif grep -qF 'session-handoff' "${d}/out4"; then
  ng "kantoku fix --queue に session-handoff が出た"
fi

# 3. --scenario を付けない kantoku fix --dry-run は session-handoff を選ばず、理由を出す
count_tasks() { ls .kantoku/tasks/*-session-handoff.md 2>/dev/null | wc -l | tr -d ' '; }
before="$(count_tasks)"
KANTOKU_WORKER=none kantoku fix --root . --dry-run >"${d}/out5" 2>&1
code5=$?
after="$(count_tasks)"
echo "--- kantoku fix --dry-run: exit=${code5}"
cat "${d}/out5"
if grep -qE 'session-handoff を選びました' "${d}/out5"; then
  ng "kantoku fix が session-handoff を選んだと出た"
fi
if [ "${after}" -gt "${before}" ]; then
  ng "session-handoff のタスクが起票された（${before} → ${after}）。session-handoff が選ばれている"
fi
reason_lines="$(grep -F 'session-handoff' "${d}/out5" | grep -F -- "${id}" | grep -F 'オーナーの判断待ち')"
if [ -z "${reason_lines}" ]; then
  ng "session-handoff を選ばなかった理由として、オーナーの判断待ちと新しいほうの発見の id（${id}）が出ていない"
fi

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: daihon validate はエラー 0 件。--queue に session-handoff は出ない。kantoku fix は session-handoff を選ばず、理由にオーナーの判断待ちと新しい発見 ${id} が出た"
exit 0
