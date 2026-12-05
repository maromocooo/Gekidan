#!/usr/bin/env bash
# daihon-check: fix-verify-pending/s2-c3
# def-hash: sha256:1e39a25de5dd8ac17e9623f8899ef578c4d756fa520ceac923502efd938aa19c
# 見本の台本を一時フォルダに写し、s2-c1・s2-c2 の操作を踏んだあと、名指しせずに 1 回きりの見張りを打つ。
# 結果の行は今までどおり「不合格: 」で始まり、依存で確かめなかったシナリオの行に、
# 通っていないチェックの id（先行調査なら spike:<id>）が出るかを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

ROOT="$(pwd)"
src="${ROOT}/Daihon/examples/v2"
sample="${ROOT}/Daihon/examples/sample-project"
for c in kantoku git; do
  command -v "${c}" >/dev/null 2>&1 || { echo "${c} が見つからない"; exit 77; }
done
[ -d "${src}" ] || { echo "Daihon/examples/v2 が見つからない"; exit 77; }
[ -d "${sample}" ] || { echo "Daihon/examples/sample-project が見つからない"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-depskip"
out1="${d}/try-depskip-out.txt"
out2="${d}/try-depskip-ignore.txt"
out="${d}/try-depskip-all.txt"

cp -R "${src}" "${w}" || { echo "見本を写せない"; exit 77; }
(
  cd "${w}" && git init -q && git add -A \
    && git -c user.name=t -c user.email=t@example.invalid commit -qm base
) || { echo "写しを git で用意できない"; exit 77; }

# 前置き: s2-c1 の操作（結果はここでは確かめない）
(
  cd "${w}" && PATH="${sample}:${PATH}" kantoku watch --once --no-model --force --scenario session-handoff > "${out1}"
)
echo "s2-c1 exit=$?"

# 前置き: s2-c2 の操作（次の一手の行があれば打つ。結果はここでは確かめない）
line="$(grep -m1 -F -- '--ignore-dependencies' "${out1}" || true)"
case "${line}" in
  *'kantoku watch'*)
    cmd="kantoku watch${line#*kantoku watch}"
    cmd="$(printf '%s' "${cmd}" | sed -e 's/[[:space:]]*$//')"
    (
      cd "${w}" && KANTOKU_STRONG_MODEL=none PATH="${sample}:${PATH}" bash -c "${cmd} --no-model" > "${out2}"
    )
    echo "s2-c2 exit=$?"
    ;;
  *) echo "s2-c2: 次の一手の行が無いので打たなかった" ;;
esac

# s2-c3 の操作
(
  cd "${w}" && PATH="${sample}:${PATH}" kantoku watch --once --no-model --force > "${out}"
)
code=$?
echo "exit=${code}"

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${code}" -eq 1 ] || ng "終了コードが 1 でない（${code}）"

first="$(grep -m1 '^\[' "${out}" || true)"
if [ -z "${first}" ]; then
  ng "[ で始まる行が無い"
else
  printf '%s\n' "${first}" | grep -qE '^\[[^]]+\] 不合格: ' \
    || ng "最初の [ の行が「[<日時>] 不合格: 」の形で始まらない: ${first}"
fi

grep -F 'session-handoff' "${out}" | grep -F '確かめていない' | grep -qF 'session-start/s1-c3' \
  || ng "session-handoff と 確かめていない を含む行に session-start/s1-c3 が無い"

grep -F 'hotkey-resume' "${out}" | grep -F '確かめていない' | grep -qF 'spike:global-hotkey' \
  || ng "hotkey-resume と 確かめていない を含む行に spike:global-hotkey が無い"

if [ "${fail}" -ne 0 ]; then
  echo "--- 標準出力 ---"
  cat "${out}"
  exit 1
fi
echo "OK"
exit 0
