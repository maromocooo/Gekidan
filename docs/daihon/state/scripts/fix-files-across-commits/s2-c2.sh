#!/usr/bin/env bash
# daihon-check: fix-files-across-commits/s2-c2
# def-hash: sha256:162f3d97e4a01084ea0c5313e7892311c1fb5955aed0682bd9ed6f8027dac425
# 開発役がサブモジュールの中だけで commit した前からある文書の書き換えが、締めの一覧に親からの場所（tool/README.md）で +1 -1 つきで出ることを確かめる。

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

mkdir -p "${S}" && cd "${S}" && printf '%s\n' '# tool' > README.md \
  && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm sub \
  || { echo "NG: サブモジュール用のリポジトリの準備に失敗"; exit 1; }

cp -R "${ROOT}/Daihon/examples/v2" "${D}/w" && cd "${D}/w" \
  && git init -q && git -c protocol.file.allow=always submodule add -q "${S}" tool \
  && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写しとサブモジュールの準備に失敗"; exit 1; }

cat > "${D}/worker.sh" <<'EOF'
printf '%s\n' '# tool（開発役が書き換えた）' > tool/README.md
git -C tool -c user.name=t -c user.email=t@example.invalid commit -qam x
touch fixed.txt
EOF

SAMPLE_CLI_FULL=1 PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:sh ${D}/worker.sh" > "${D}/out.txt" 2> "${D}/err.txt"
code=$?
echo "exit=${code}"

ok=1

if [ "${code}" -ne 0 ]; then
  echo "NG: kantoku fix の終了コードが 0 でなかった: ${code}"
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

# 最後の空でない行より前に、tool/README.md と +1 と -1 を含む行があるか
nonempty="$(grep -v '^[[:space:]]*$' "${D}/out.txt")"
n="$(printf '%s\n' "${nonempty}" | wc -l | tr -d ' ')"
before="$(printf '%s\n' "${nonempty}" | head -n "$((n - 1))")"
if ! printf '%s\n' "${before}" | grep -F 'tool/README.md' | grep -F -e '+1' | grep -qF -e '-1'; then
  echo "NG: 判定の行より前に tool/README.md と +1 と -1 を含む行が無い"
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
