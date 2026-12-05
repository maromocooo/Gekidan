#!/usr/bin/env bash
# daihon-check: fix-verify-pending/s2-c1
# def-hash: sha256:158d0918434f0b343d34cf379df36bbe0bb88189a7626e42ba302130b641a3b1
# 見本の台本を一時フォルダに写し、依存（session-start）が通っていない session-handoff を名指しして
# 1 回きりの見張りを打つ。結果の行が「確かめていない」になり、通っていないチェックと
# --ignore-dependencies の次の一手が出るかを確かめる。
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
out="${d}/try-depskip-out.txt"

cp -R "${src}" "${w}" || { echo "見本を写せない"; exit 77; }
(
  cd "${w}" && git init -q && git add -A \
    && git -c user.name=t -c user.email=t@example.invalid commit -qm base
) || { echo "写しを git で用意できない"; exit 77; }

(
  cd "${w}" && PATH="${sample}:${PATH}" kantoku watch --once --no-model --force --scenario session-handoff > "${out}"
)
code=$?
echo "exit=${code}"

fail=0
ng() { echo "NG: $*"; fail=1; }

[ "${code}" -eq 0 ] || ng "終了コードが 0 でない（${code}）"

first="$(grep -m1 '^\[' "${out}" || true)"
if [ -z "${first}" ]; then
  ng "[ で始まる行が無い"
else
  rest="${first#*]}"
  rest="${rest# }"
  case "${rest}" in
    合格*) ng "最初の [ の行の ] のあとが「合格」で始まる: ${first}" ;;
    不合格*) ng "最初の [ の行の ] のあとが「不合格」で始まる: ${first}" ;;
  esac
  case "${first}" in
    *確かめていない*) : ;;
    *) ng "最初の [ の行に「確かめていない」が無い: ${first}" ;;
  esac
fi

grep -qF 'session-start/s1-c3' "${out}" || ng "session-start/s1-c3 を含む行が無い"

grep -F 'kantoku watch' "${out}" | grep -F -- '--scenario session-handoff' | grep -qF -- '--ignore-dependencies' \
  || ng "kantoku watch・--scenario session-handoff・--ignore-dependencies をどれも含む行が無い"

if [ "${fail}" -ne 0 ]; then
  echo "--- 標準出力 ---"
  cat "${out}"
  exit 1
fi
echo "OK"
exit 0
