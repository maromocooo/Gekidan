#!/usr/bin/env bash
# daihon-check: fix-stop-on-script/s5-c1
# def-hash: sha256:67bfc835081a87b6a54fc3099d73b7ab0e6272ce146d44acd524782acbd57124
# s4-c1 と同じ準備・修正ループ・[declined] の 1 行のあと、偽の開発役（原因は台本）で
# --scenario を付けずに kantoku fix を回し、順番待ちから session-handoff を選んで、
# Sakka が台本の側ではないと仕分けたのにまた台本の側と報告したので止めたこと、
# 「merge しない」で 0 でない終了コード、開発役が 1 回だけ呼ばれたこと、
# stuck の知らせが 2 つで新しいほうに前の発見の id・Sakka の理由・オーナーの判断があること、
# stuck の発見が 2 つで新しいほうにまた台本の側と報告されたこと・オーナーの判断があることを確かめる。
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

# ---- 本番: 数を消して、--scenario を付けずに回す ----
rm -f "${tools}/calls"
PATH="${sample}:${PATH}" kantoku fix --root . --yes --no-model --max-retries 3 \
  --worker "cmd:sh ${tools}/worker.sh" >"${d}/out2" 2>&1
code=$?
echo "--- kantoku fix（--scenario なし）: exit=${code}"
cat "${d}/out2"

fail=0
ng() { echo "NG: $1"; fail=1; }

# 1. 順番待ちから session-handoff を選んだ
if ! grep -F '順番待ち' "${d}/out2" | grep -F 'session-handoff' | grep -qF '選'; then
  ng "順番待ちから session-handoff を選んだと出ていない"
fi
# 2. Sakka が台本の側ではないと仕分けたのに、開発役がまた台本の側と報告したので止めた
if ! grep -F 'Sakka' "${d}/out2" | grep -F '台本の側ではない' | grep -F 'また' | grep -F '台本の側と報告' | grep -qF '止め'; then
  ng "Sakka が台本の側ではないと仕分けたのに開発役がまた台本の側と報告したので止めた、と出ていない"
fi
# 3. 最後の行が「merge しない」
last="$(grep -v '^[[:space:]]*$' "${d}/out2" | tail -n 1)"
case "${last}" in
  *"merge しない"*) ;;
  *) ng "最後の行が「merge しない」ではない: ${last}" ;;
esac
# 4. 終了コードが 0 でない
if [ "${code}" -eq 0 ]; then
  ng "kantoku fix の終了コードが 0"
fi

# 5. 開発役は 1 回だけ呼ばれた
n=0
if [ -f "${tools}/calls" ]; then n="$(wc -l < "${tools}/calls" | tr -d ' ')"; fi
echo "--- wc -l < calls: ${n}"
if [ "${n}" != "1" ]; then
  ng "開発役が呼ばれた回数が 1 ではない（${n}）"
fi

# 6. notifications.jsonl: stuck が 2 つ、新しいほうの本文
nf=".kantoku/notifications.jsonl"
if [ ! -f "${nf}" ]; then
  ng "${nf} がない"
else
  echo "--- cat ${nf}"
  cat "${nf}"
  ns="$(jq -s '[.[] | select(.kind == "stuck")] | length' "${nf}")"
  if [ "${ns}" != "2" ]; then
    ng "kind が stuck の知らせが 2 つではない（${ns}）"
  fi
  jq -rs '[.[] | select(.kind == "stuck")] | sort_by(.at) | last | (.title // "") + "\n" + (.body // "")' "${nf}" >"${d}/nbody"
  if ! grep -F '前に' "${d}/nbody" | grep -F '台本の側ではないと仕分け' | grep -F 'また' | grep -qF '台本の側と報告'; then
    ng "新しい知らせの本文に、Sakka が前に台本の側ではないと仕分けたのにまた台本の側と報告されたことがない"
  fi
  if ! grep -qF -- "${prev}" "${d}/nbody"; then
    ng "新しい知らせの本文に前の発見の id（${prev}）がない"
  fi
  if ! grep -qF 's2-c1 の期待どおりに handoff を作れば通る' "${d}/nbody"; then
    ng "新しい知らせの本文に Sakka の理由「s2-c1 の期待どおりに handoff を作れば通る」がない"
  fi
  if ! grep -qF 'オーナーの判断' "${d}/nbody"; then
    ng "新しい知らせの本文にオーナーの判断が要ることがない"
  fi
fi

# 7. 発見: stuck の session-handoff が 2 つ、新しいほうの要約か詳しい説明
set -- daihon/state/findings/*.json
if [ ! -f "$1" ]; then
  ng "発見が置かれていない"
else
  echo "--- jq（発見）"
  jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | "\(.at) \(.id) \(.summary) \(.detail // "")"' "$@"
  nk="$(jq -s '[.[] | select(.kind == "stuck" and .scenario == "session-handoff")] | length' "$@")"
  if [ "${nk}" != "2" ]; then
    ng "kind が stuck で scenario が session-handoff の発見が 2 つではない（${nk}）"
  fi
  jq -rs '[.[] | select(.kind == "stuck" and .scenario == "session-handoff")] | sort_by(.at) | last | "\(.summary // "")\n\(.detail // "")"' "$@" >"${d}/fbody"
  if ! grep -F 'また' "${d}/fbody" | grep -qF '台本の側と報告'; then
    ng "新しい発見の要約・詳しい説明に、また台本の側と報告されたことがない"
  fi
  if ! grep -qF 'オーナーの判断' "${d}/fbody"; then
    ng "新しい発見の要約・詳しい説明に、オーナーの判断が要ることがない"
  fi
fi

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "OK: 順番待ちから session-handoff を選び、また台本の側と報告されたので止めて「merge しない」（exit=${code}）。開発役は 1 回。stuck の知らせと発見が 2 つずつで、新しいほうに前の発見 ${prev}・Sakka の理由・オーナーの判断がある"
exit 0
