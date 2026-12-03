#!/usr/bin/env bash
# daihon-check: fix-stop-on-script/s3-c1
# def-hash: sha256:789201106e169fce29454997fe270f1235999ec605732e1b8b7206e51db6aae9
# 偽の開発役（原因は製品と報告する）で kantoku fix を --max-retries 2 で回し、
# 台本の側の報告で止めたとは出さず、2 回の試行を使い切ってから最後の行に「merge しない」と出ること、
# 開発役が 2 回呼ばれたことを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

root="$(pwd)"
src="${root}/Daihon/examples/v2"
sample="${root}/Daihon/examples/sample-project"
if ! command -v kantoku >/dev/null 2>&1; then echo "kantoku が見つからない"; exit 77; fi
if ! command -v git >/dev/null 2>&1; then echo "git が見つからない"; exit 77; fi
if [ ! -d "${src}" ]; then echo "Daihon/examples/v2 が見つからない"; exit 77; fi
if [ ! -d "${sample}" ]; then echo "Daihon/examples/sample-project が見つからない"; exit 77; fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# s2-c1 と同じ偽の開発役: 呼ばれるたびに calls に 1 行足し、製品は変えず、要約と原因の行を出す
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

w="${d}/try-fixstop3"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || exit 1

FAKE_CAUSE=product PATH="${sample}:${PATH}" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 2 \
  --worker "cmd:sh ${tools}/worker.sh" >"${d}/out" 2>"${d}/err"
code=$?
cat "${d}/err" "${d}/out"
echo "exit=${code}"

fail=0
ng() { echo "NG: $1"; fail=1; }

all="$(cat "${d}/err" "${d}/out")"

# 1. 台本の側の報告で止めたとは出さない
if printf '%s\n' "${all}" | grep -E '台本' | grep -qE '止め'; then
  ng "台本の側の報告で止めたと出ている"
fi
if printf '%s\n' "${all}" | grep -qE '残りの試行を回さず'; then
  ng "残りの試行を回さずに止めたと出ている"
fi

# 2. 2 回の試行を使い切った
printf '%s\n' "${all}" | grep -qE '試行 2/2|2 回試しても' \
  || ng "2 回目の試行が出ていない（試行を使い切っていない）"

# 3. 最後の行が「merge しない」
last="$(grep -v '^[[:space:]]*$' "${d}/out" | tail -n 1)"
printf '%s\n' "${last}" | grep -q 'merge しない' \
  || ng "最後の行が「merge しない」ではない: ${last}"

# 4. 開発役は 2 回呼ばれた（wc -l は 2）
calls=0
if [ -f "${tools}/calls" ]; then calls="$(wc -l < "${tools}/calls" | tr -d ' ')"; fi
echo "calls=${calls}"
[ "${calls}" = "2" ] || ng "開発役が呼ばれた回数が 2 でない（${calls} 回）"

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: 原因が製品の報告では止めずに 2 回の試行を使い切り、最後の行が merge しないで終わった（開発役は 2 回）"
exit 0
