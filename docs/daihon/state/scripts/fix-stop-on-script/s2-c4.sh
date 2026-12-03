#!/usr/bin/env bash
# daihon-check: fix-stop-on-script/s2-c4
# def-hash: sha256:ff9899f95da33b3f2fca7b9f877001b28c55d0268d4601b89702680aaf8601d9
# s2-c1 と同じ準備（偽の開発役が原因を台本と報告する）で kantoku fix を回して止めたあと、
# s2-c3 の --scenario なしの --dry-run に続けて、--scenario session-handoff で名指しした
# kantoku fix --dry-run が Sakka の仕分け待ちを理由に断らず session-handoff を回すと出し、
# session-handoff のタスクが 1 つ増えることを確かめる。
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

# 前提: Sakka の仕分け待ち（kind: stuck の発見が置かれている）になっていること
fid=""
set -- daihon/state/findings/*.json
if [ -f "$1" ]; then
  fid="$(jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | .id' "$@" | head -n 1)"
fi
echo "s2-c2 の発見の id: ${fid}"
if [ -z "${fid}" ]; then
  echo "NG: 前提の s2-c2 の発見（kind: stuck、scenario: session-handoff）が置かれていない（仕分け待ちになっていない）"
  exit 1
fi

# s2-c3: --scenario を付けない --dry-run（ここでは確かめない。手順を同じ順に踏むため）
KANTOKU_WORKER=none kantoku fix --root . --dry-run >"${d}/out2" 2>&1
echo "kantoku fix --dry-run（s2-c3）: exit=$?"

# ---- s2-c4: --scenario で名指しした --dry-run ----
# タスクのファイル名は秒までの時刻で付くので、人が続けて打つときと同じく、
# 直前のタスクと同じ秒のうちには打たない（同じ秒だと同じ名前に上書きされ、数が増えない）
last="$(ls .kantoku/tasks/*-session-handoff.md 2>/dev/null | tail -n 1)"
last="$(basename "${last:-none}" | cut -c1-15)"
while [ "$(date +%Y%m%d-%H%M%S)" = "${last}" ]; do sleep 0.2; done
before=$(ls .kantoku/tasks/*-session-handoff.md 2>/dev/null | wc -l)
KANTOKU_WORKER=none kantoku fix --root . --scenario session-handoff --dry-run >"${d}/out3" 2>&1
code3=$?
after=$(ls .kantoku/tasks/*-session-handoff.md 2>/dev/null | wc -l)
diff_n="$((after - before))"
echo "--- kantoku fix --scenario session-handoff --dry-run: exit=${code3}"
cat "${d}/out3"
echo "echo: ${diff_n}"

fail=0
ng() { echo "NG: $1"; fail=1; }

# Sakka の仕分け待ちを理由に断らず、session-handoff を回すと出す
if [ "${code3}" -ne 0 ]; then
  ng "kantoku fix が終了コード ${code3} で終わった（断った）"
fi
if ! grep -F 'session-handoff' "${d}/out3" | grep -qE '回します|起票しました|選びました'; then
  ng "session-handoff を回すと出ていない"
fi
# タスクが 1 つ増えた
if [ "${diff_n}" != "1" ]; then
  ng "echo が 1 ではない（${diff_n}）"
fi

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: 仕分け待ち（発見 ${fid}）でも --scenario で名指しすれば断らず session-handoff を回すと出て、タスクが 1 つ増えた"
exit 0
