#!/usr/bin/env bash
# daihon-check: fix-stop-on-script/s4-c1
# def-hash: sha256:efab2ca26a0af8326bfac0da3a82bbc543aee51f7b264bce0d69e3d4597abf23
# s2-c1 と同じ準備（偽の開発役が原因を台本と報告する）で kantoku fix を回して止めたあと、
# 置かれた発見（kind: stuck）を Sakka が [declined] と仕分けた 1 行を triage.md に足し、
# daihon validate がエラー 0 件で、kantoku fix --queue に session-handoff が出て、
# 戻った理由として Sakka が台本の側ではないと仕分けたことと発見の id が出ることを確かめる。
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

w="${d}/try-fixstop5"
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

# 置かれた発見の id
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

# Sakka の仕分けに当たる 1 行
printf -- '- \x60%s\x60 [declined]: 台本の側ではない。s2-c1 の期待どおりに handoff を作れば通る\n' "${id}" >> daihon/triage.md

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
# 戻った理由: Sakka が台本の側ではないと仕分けたことと、その発見の id（同じ行に）
reason="$(grep -F -- "${id}" "${d}/out3" | grep -F 'Sakka' | grep -E '台本の側ではない')"
if [ -z "${reason}" ]; then
  ng "戻った理由として、Sakka が台本の側ではないと仕分けたことと発見の id（${id}）が出ていない"
fi

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: daihon validate はエラー 0 件。--queue に session-handoff と、戻った理由（Sakka が台本の側ではないと仕分けた、発見 ${id}）が出た"
exit 0
