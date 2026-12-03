#!/usr/bin/env bash
# daihon-check: fix-stop-on-script/s4-c4
# def-hash: sha256:c1770a40646b1e483867e9d6848f6d18052bee5309901e2f654e5f3fb2d02db0
# s2-c1 と同じ準備（偽の開発役が原因を台本と報告する）で kantoku fix を回して止めたあと、
# 置かれた発見（kind: stuck）を Sakka が台本を直して [applied] と仕分けた 1 行を triage.md に足し、
# daihon validate がエラー 0 件で、kantoku fix --queue に session-handoff と戻った理由（Sakka が台本を直した、発見の id）が出て、
# --scenario なしの dry-run が順番待ちから session-handoff を選び、新しいほうのタスクに、前の試行で開発役が
# 台本の側と報告したこと・その報告の文・Sakka がどう直したかが書かれていることを確かめる。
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

w="${d}/try-fixstop6"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || exit 1

# s2-c1 と同じ修正ループ: 開発役が「台本」と報告して止まる
PATH="${sample}:${PATH}" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 3 \
  --worker "cmd:sh ${tools}/worker.sh" >"${d}/out1" 2>&1
echo "kantoku fix（s2-c1 と同じ）: exit=$?"
tail -n 3 "${d}/out1"

fail=0
ng() { echo "NG: $1"; fail=1; }

# 置かれた発見の id（s4-c1 と同じやり方）
id=""
set -- daihon/state/findings/*.json
if [ -f "$1" ]; then
  id="$(jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | .id' "$@" | head -n 1)"
fi
echo "発見の id: ${id}"
if [ -z "${id}" ]; then
  echo "NG: 発見（kind: stuck、scenario: session-handoff）が置かれていない"
  exit 1
fi

# Sakka が台本を直した仕分けに当たる 1 行
printf -- '- \x60%s\x60 [applied] session-handoff: s2-c1 の期待を試験台に合わせて直した\n' "${id}" >> daihon/triage.md

# ---- 1. daihon validate ----
daihon validate >"${d}/out2" 2>&1
code2=$?
echo "--- daihon validate: exit=${code2}"
cat "${d}/out2"
if ! grep -qE 'エラー 0 件' "${d}/out2"; then
  ng "daihon validate がエラー 0 件と出していない"
fi

# ---- 2. kantoku fix --queue ----
kantoku fix --root . --queue >"${d}/out3" 2>&1
code3=$?
echo "--- kantoku fix --queue: exit=${code3}"
cat "${d}/out3"
if ! grep -qF 'session-handoff' "${d}/out3"; then
  ng "kantoku fix --queue に session-handoff が出ていない"
fi
# 戻った理由: Sakka が台本を直したことと、その発見の id（同じ行に）
reason="$(grep -F -- "${id}" "${d}/out3" | grep -F 'Sakka' | grep -E '台本を直した')"
if [ -z "${reason}" ]; then
  ng "戻った理由として、Sakka が台本を直したことと発見の id（${id}）が出ていない"
fi

# ---- 3. --scenario を付けずに dry-run ----
KANTOKU_WORKER=none kantoku fix --root . --dry-run >"${d}/out4" 2>&1
code4=$?
echo "--- kantoku fix --dry-run: exit=${code4}"
cat "${d}/out4"
if ! grep -F 'session-handoff' "${d}/out4" | grep -qE '順番待ち'; then
  ng "kantoku fix が順番待ちから session-handoff を選んだと出ていない"
fi

# 新しいほうのタスク
task=""
set -- .kantoku/tasks/*-session-handoff.md
if [ -f "$1" ]; then
  task="$(ls -t .kantoku/tasks/*-session-handoff.md | head -n 1)"
fi
if [ -z "${task}" ]; then
  echo "NG: .kantoku/tasks/*-session-handoff.md が無い"
  exit 1
fi
echo "--- タスク: ${task}"
cat "${task}"

# 4. 前の試行で開発役が台本の側と報告したこと
if ! grep -E '開発役' "${task}" | grep -qE '台本の側'; then
  ng "タスクに、前の試行で開発役が台本の側と報告したことが書かれていない"
fi
# 5. その報告の文
if ! grep -qF 's2-c1 の期待が試験台の sample-cli と食い違う' "${task}"; then
  ng "タスクに、報告の文「s2-c1 の期待が試験台の sample-cli と食い違う」が書かれていない"
fi
# 6. Sakka がどう直したか
if ! grep -qE 'Sakka' "${task}"; then
  ng "タスクに、Sakka の仕分けが書かれていない"
fi
if ! grep -qF 's2-c1 の期待を試験台に合わせて直した' "${task}"; then
  ng "タスクに、Sakka がどう直したか「s2-c1 の期待を試験台に合わせて直した」が書かれていない"
fi

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: validate はエラー 0 件。--queue に session-handoff と戻った理由（Sakka が台本を直した、発見 ${id}）。dry-run は順番待ちから選び、タスクに前の報告（台本の側、報告の文）と Sakka の直し方が書かれていた"
exit 0
