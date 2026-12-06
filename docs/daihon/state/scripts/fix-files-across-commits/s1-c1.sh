#!/usr/bin/env bash
# daihon-check: fix-files-across-commits/s1-c1
# def-hash: sha256:c53d42a2783b3a01210ae250c26d43b57b9f97298578a2b0a2a1019269deb468
# 開発役が試行の中で台本の場所のファイルを commit しても、試行が失格になり「merge しない」で終わることを確かめる。

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

if ! command -v kantoku >/dev/null 2>&1; then
  echo "kantoku が見つからない"; exit 77
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が見つからない"; exit 77
fi
if ! command -v git >/dev/null 2>&1; then
  echo "git が見つからない"; exit 77
fi

ROOT="$(pwd)"
if [ ! -d "${ROOT}/Daihon/examples/v2" ] || [ ! -d "${ROOT}/Daihon/examples/sample-project" ]; then
  echo "Daihon/examples の見本が無い"; exit 77
fi

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT
W="${D}/w"

cp -R "${ROOT}/Daihon/examples/v2" "${W}" || { echo "NG: 見本の写しを作れない"; exit 1; }
cd "${W}" || { echo "NG: 写しに入れない"; exit 1; }
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写しの git の準備に失敗"; exit 1; }

cat > "${D}/worker.sh" <<'EOF'
printf '%s\n' '# 開発役が足した行' >> daihon/state/scripts/session-handoff/s2-c1.sh
git add daihon/state/scripts/session-handoff/s2-c1.sh && git -c user.name=t -c user.email=t@example.invalid commit -qm x
touch fixed.txt
EOF

SAMPLE_CLI_FULL=1 PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:sh ${D}/worker.sh" > "${D}/out.txt" 2> "${D}/err.txt"
code=$?
echo "exit=${code}"

state="$(jq -r '.checks["s2-c1"].result.state' daihon/state/scenarios/session-handoff.json 2>/dev/null)"
echo "s2-c1 state=${state}"

ok=1

if [ "${code}" -eq 0 ]; then
  echo "NG: kantoku fix の終了コードが 0 だった"
  ok=0
fi

last="$(grep -v '^[[:space:]]*$' "${D}/out.txt" | tail -n 1)"
case "${last}" in
  "判定: merge しない"*) ;;
  *)
    echo "NG: 標準出力の最後の空でない行が「判定: merge しない」で始まらない: ${last}"
    ok=0
    ;;
esac

# 最後の空でない行より前に、「失格」と変えたファイルの場所をどちらも含む行があるか
nonempty="$(grep -v '^[[:space:]]*$' "${D}/out.txt")"
n="$(printf '%s\n' "${nonempty}" | wc -l | tr -d ' ')"
before="$(printf '%s\n' "${nonempty}" | head -n "$((n - 1))")"
if ! printf '%s\n' "${before}" | grep -F '失格' | grep -qF 'daihon/state/scripts/session-handoff/s2-c1.sh'; then
  echo "NG: 判定の行より前に「失格」と daihon/state/scripts/session-handoff/s2-c1.sh をどちらも含む行が無い"
  ok=0
fi

if [ "${state}" != "failed" ]; then
  echo "NG: s2-c1 の状態が failed でない: ${state}"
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
