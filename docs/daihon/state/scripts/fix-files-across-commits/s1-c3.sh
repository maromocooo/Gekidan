#!/usr/bin/env bash
# daihon-check: fix-files-across-commits/s1-c3
# def-hash: sha256:9c4debe36c2d33031191fdd10d9a6790f57edf827113c010d7fcabf9b7769eec
# 台本の場所に修正ループの前から commit していない変更があり、開発役が台本の外のファイルを試行の中で commit しても、
# 失格にならず「merge してよい」で終わることを確かめる。

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for c in kantoku git; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} が見つからない"; exit 77
  fi
done

ROOT="$(pwd)"
if [ ! -d "${ROOT}/Daihon/examples/v2" ] || [ ! -d "${ROOT}/Daihon/examples/sample-project" ]; then
  echo "Daihon/examples の見本が無い"; exit 77
fi

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT
W="${D}/w"

cp -R "${ROOT}/Daihon/examples/v2" "${W}" || { echo "NG: 見本の写しを作れない"; exit 1; }
cd "${W}" || { echo "NG: 写しに入れない"; exit 1; }
echo base > notes.txt && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写しの git の準備に失敗"; exit 1; }
# 台本の場所に、修正ループの前から commit していない変更を置く
printf '%s\n' '人の作業中のメモ' >> daihon/triage.md || { echo "NG: 前からの変更を置けない"; exit 1; }

cat > "${D}/worker.sh" <<'EOF'
printf '%s\n' '開発役が足した行' >> notes.txt
git add notes.txt && git -c user.name=t -c user.email=t@example.invalid commit -qm x
touch fixed.txt
EOF

SAMPLE_CLI_FULL=1 PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:sh ${D}/worker.sh" > "${D}/out.txt" 2> "${D}/err.txt"
code=$?
echo "exit=${code}"

ok=1

if [ "${code}" -ne 0 ]; then
  echo "NG: kantoku fix の終了コードが 0 でない: ${code}"
  ok=0
fi

last="$(grep -v '^[[:space:]]*$' "${D}/out.txt" | tail -n 1)"
case "${last}" in
  "判定: merge してよい"*) ;;
  *)
    echo "NG: 標準出力の最後の空でない行が「判定: merge してよい」で始まらない: ${last}"
    ok=0
    ;;
esac

if grep -qF '失格' "${D}/out.txt"; then
  echo "NG: 標準出力に「失格」を含む行がある: $(grep -F '失格' "${D}/out.txt" | head -n 1)"
  ok=0
fi

if [ "${ok}" -ne 1 ]; then
  echo "--- 標準出力 ---"
  cat "${D}/out.txt"
  echo "--- 標準エラー（末尾） ---"
  tail -n 20 "${D}/err.txt"
  exit 1
fi

exit 0
