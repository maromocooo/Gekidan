#!/usr/bin/env bash
# daihon-check: fix-verify-pending/s2-c2
# def-hash: sha256:58d82b943a593daa9faf5b6cccd4354a4afaeb501ac999e6ed0e82472f3a8979
# s2-c1 と同じ準備で session-handoff を名指しした見張りを打ち、出てきた --ignore-dependencies の行の
# 「kantoku watch」から行末までを、写しのフォルダで「 --no-model」を足して打つ。
# 依存を無視して session-handoff を確かめ、session-handoff/s1-c2 が落ちたと出るかを確かめる。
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

cp -R "${src}" "${w}" || { echo "見本を写せない"; exit 77; }
(
  cd "${w}" && git init -q && git add -A \
    && git -c user.name=t -c user.email=t@example.invalid commit -qm base
) || { echo "写しを git で用意できない"; exit 77; }

# s2-c1 の操作
(
  cd "${w}" && PATH="${sample}:${PATH}" kantoku watch --once --no-model --force --scenario session-handoff > "${out1}"
)
echo "s2-c1 exit=$?"

line="$(grep -m1 -F -- '--ignore-dependencies' "${out1}" || true)"
case "${line}" in
  *'kantoku watch'*) : ;;
  *)
    echo "NG: s2-c1 の標準出力に、kantoku watch と --ignore-dependencies を含む行が無い"
    echo "--- s2-c1 の標準出力 ---"
    cat "${out1}"
    exit 1
    ;;
esac
cmd="kantoku watch${line#*kantoku watch}"
cmd="$(printf '%s' "${cmd}" | sed -e 's/[[:space:]]*$//')"
echo "打つコマンド: ${cmd} --no-model"

# s2-c2 の操作（終了コードは期待に無いので見ない）
(
  cd "${w}" && KANTOKU_STRONG_MODEL=none PATH="${sample}:${PATH}" bash -c "${cmd} --no-model" > "${out2}"
)
echo "exit=$?"

if grep -F 'session-handoff/s1-c2' "${out2}" | grep -qF '落ちた'; then
  echo "OK: session-handoff/s1-c2 が落ちたと出る行がある"
  exit 0
fi
echo "NG: session-handoff/s1-c2 が落ちたと出る行が無い"
echo "--- 標準出力 ---"
cat "${out2}"
exit 1
