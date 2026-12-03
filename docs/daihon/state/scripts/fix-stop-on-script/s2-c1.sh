#!/usr/bin/env bash
# daihon-check: fix-stop-on-script/s2-c1
# def-hash: sha256:57e4f6032a8799a2843a31bdf41ac280b05576e794ca592052864d12ec4d963b
# 偽の開発役（原因は台本と報告する）で kantoku fix を回し、1 回目の試行のあとで止まること、
# 最後の行が「merge しない」で終了コードが 0 でないこと、開発役が 1 回だけ呼ばれたこと、
# 止めたあとに見張り直していない（状態のファイルが変わっていない）ことを確かめる。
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

# 偽の開発役: 呼ばれるたびに calls に 1 行足し、製品は変えず、要約と原因の行を出す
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
  --worker "cmd:sh ${tools}/worker.sh" >"${d}/out" 2>"${d}/err"
code=$?
cat "${d}/err" "${d}/out"
echo "exit=${code}"

fail=0
ng() { echo "NG: $1"; fail=1; }

all="$(cat "${d}/err" "${d}/out")"

# 1. 開発役が台本の側の食い違いと報告したので、残りの試行を回さずに止めたことを出す
printf '%s\n' "${all}" | grep -E '台本' | grep -E '残りの試行を回さず' | grep -qE '止め' \
  || ng "開発役が台本の側と報告したので残りの試行を回さずに止めたことが出ていない"

# 2. 最後の行が「merge しない」
last="$(grep -v '^[[:space:]]*$' "${d}/out" | tail -n 1)"
printf '%s\n' "${last}" | grep -q 'merge しない' \
  || ng "最後の行が「merge しない」ではない: ${last}"

# 3. 終了コードは 0 でない
[ "${code}" -ne 0 ] || ng "終了コードが 0"

# 4. 開発役は 1 回だけ呼ばれた
calls=0
if [ -f "${tools}/calls" ]; then calls="$(wc -l < "${tools}/calls" | tr -d ' ')"; fi
echo "calls=${calls}"
[ "${calls}" = "1" ] || ng "開発役が呼ばれた回数が 1 でない（${calls} 回）"

# 5. 止めたあとに見張り直していない（状態のファイルが変わっていない）
st="$(git status --porcelain -- daihon/state/scenarios/session-handoff.json)"
[ -z "${st}" ] || ng "daihon/state/scenarios/session-handoff.json が変わっている: ${st}"

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: 台本の側の報告で 1 回目の試行のあとに止まり、merge しないで終わった（開発役は 1 回、見張り直しなし）"
exit 0
