#!/usr/bin/env bash
# daihon-check: fix-files-across-commits/s1-c2
# def-hash: sha256:5bcb2ffab07489e5703dfbb1b7dc402225c2e2aac1dd544f7e4fff6a13aaf66e
# 開発役がサブモジュールの中の原本の場所のファイルをサブモジュールの中だけで commit しても、試行が失格になり「merge しない」で終わることを確かめる。

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

if ! command -v kantoku >/dev/null 2>&1; then
  echo "kantoku が見つからない"; exit 77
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
S="${D}/sub"

mkdir -p "${S}/examples" && cd "${S}" && echo base > examples/sample.txt \
  && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm sub \
  || { echo "NG: サブモジュール用のリポジトリの準備に失敗"; exit 1; }

cp -R "${ROOT}/Daihon/examples/v2" "${D}/w" && cd "${D}/w" \
  && printf '%s\n' '{ "original_dirs": ["tool/examples"] }' > .kantoku-guard.json \
  && git init -q && git -c protocol.file.allow=always submodule add -q "${S}" tool \
  && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写しとサブモジュールの準備に失敗"; exit 1; }

cat > "${D}/worker.sh" <<'EOF'
printf '%s\n' '開発役が足した行' >> tool/examples/sample.txt
git -C tool -c user.name=t -c user.email=t@example.invalid commit -qam x
touch fixed.txt
EOF

SAMPLE_CLI_FULL=1 PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:sh ${D}/worker.sh" > "${D}/out.txt" 2> "${D}/err.txt"
code=$?
echo "exit=${code}"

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
if ! printf '%s\n' "${before}" | grep -F '失格' | grep -qF 'tool/examples/sample.txt'; then
  echo "NG: 判定の行より前に「失格」と tool/examples/sample.txt をどちらも含む行が無い"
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
