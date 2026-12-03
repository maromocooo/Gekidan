#!/usr/bin/env bash
# daihon-check: fix-stop-on-script/s4-c2
# def-hash: sha256:c20dceff227ac8e0ae07f383c5be81886a81b74f0fb04c67c27e784391c88b05
# s4-c1 と同じ準備（偽の開発役が原因を台本と報告して止まり、Sakka が [declined] と仕分けた 1 行を足す）のあと、
# --scenario を付けずに KANTOKU_WORKER=none kantoku fix --dry-run を回し、順番待ちから session-handoff を
# 選んだと出ること、新しいほうのタスクに、前の試行で開発役が台本の側と報告したこと・その報告の文・
# Sakka が台本の側ではないと仕分けた理由・また「台本」と報告するとオーナーの判断待ちになることが
# 書かれていることを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

root="$(pwd)"
src="${root}/Daihon/examples/v2"
sample="${root}/Daihon/examples/sample-project"
for c in kantoku git jq; do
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

# 置かれた発見の id（s4-c1 と同じ）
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

# Sakka の仕分けに当たる 1 行（s4-c1 と同じ）
printf -- '- \x60%s\x60 [declined]: 台本の側ではない。s2-c1 の期待どおりに handoff を作れば通る\n' "${id}" >> daihon/triage.md

fail=0
ng() { echo "NG: $1"; fail=1; }

# ---- このチェックの操作: --scenario を付けずに dry-run ----
KANTOKU_WORKER=none kantoku fix --root . --dry-run >"${d}/out2" 2>&1
code2=$?
echo "--- kantoku fix --dry-run: exit=${code2}"
cat "${d}/out2"

# 1. 順番待ちから session-handoff を選んだと出る
if ! grep -F 'session-handoff' "${d}/out2" | grep -qE '順番待ち'; then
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

# 2. 前の試行で開発役が台本の側と報告したこと
if ! grep -E '開発役' "${task}" | grep -qE '台本の側'; then
  ng "タスクに、前の試行で開発役が台本の側と報告したことが書かれていない"
fi
# 3. その報告の文
if ! grep -qF 's2-c1 の期待が試験台の sample-cli と食い違う' "${task}"; then
  ng "タスクに、報告の文「s2-c1 の期待が試験台の sample-cli と食い違う」が書かれていない"
fi
# 4. Sakka が台本の側ではないと仕分けた理由
if ! grep -qE 'Sakka' "${task}" || ! grep -qE '台本の側ではない' "${task}"; then
  ng "タスクに、Sakka が台本の側ではないと仕分けたことが書かれていない"
fi
if ! grep -qF 's2-c1 の期待どおりに handoff を作れば通る' "${task}"; then
  ng "タスクに、Sakka の理由「s2-c1 の期待どおりに handoff を作れば通る」が書かれていない"
fi
# 5. また「台本」と報告するとオーナーの判断待ちになること
if ! grep -E 'オーナー' "${task}" | grep -qE '判断'; then
  ng "タスクに、また「台本」と報告するとオーナーの判断待ちになることが書かれていない"
fi

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: 順番待ちから session-handoff を選び、タスクに前の報告（台本の側、報告の文）・Sakka の理由・オーナーの判断待ちになることが書かれていた"
exit 0
