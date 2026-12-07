#!/usr/bin/env bash
# daihon-check: fix-files-across-commits/s2-c2
# def-hash: sha256:cf5607ece5a6b6e5d88acecbc93f94276b61791026714739da9638ab7b6a5b8f
# 開発役がサブモジュールの中だけで commit した前からある文書の書き換えが、
# 締めの一覧に親からの場所（tool/README.md）で +1 -1 つきで出ることを確かめる。
# 写しは commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で session-handoff/s1-c1 を除く。

ROOT="$(pwd)"

KANTOKU=""
if command -v kantoku >/dev/null 2>&1; then
  KANTOKU="$(command -v kantoku)"
elif [ -x "${HOME}/Gekidan/.tools/bin/kantoku" ]; then
  KANTOKU="${HOME}/Gekidan/.tools/bin/kantoku"
elif [ -x "${ROOT}/Kantoku/target/release/kantoku" ]; then
  KANTOKU="${ROOT}/Kantoku/target/release/kantoku"
else
  echo "kantoku の実行ファイルが見つからない"
  exit 77
fi
for t in git jq awk; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "${t} が見つからない"
    exit 77
  fi
done
if [ ! -d "${ROOT}/Daihon/examples/v2" ] || [ ! -d "${ROOT}/Daihon/examples/sample-project" ]; then
  echo "Daihon/examples の見本が見つからない"
  exit 77
fi

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT
S="${D}/sub"

# サブモジュールにするリポジトリ
mkdir -p "${S}" && cd "${S}" && printf '%s\n' '# tool' > README.md \
  && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm sub \
  || { echo "NG: サブモジュール用のリポジトリの準備に失敗"; exit 1; }

# 写し（commit の前に準備 H）
cp -R "${ROOT}/Daihon/examples/v2" "${D}/w" && cd "${D}/w" \
  || { echo "NG: 見本の写しに失敗"; exit 1; }
H="$(mktemp -d "${D}/h.XXXXXX")" &&
  awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' \
    daihon/scenarios/session-handoff.md > "${H}/sh.md" &&
  cp "${H}/sh.md" daihon/scenarios/session-handoff.md &&
  jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" &&
  cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json &&
  rm -f daihon/state/scripts/session-handoff/s1-c1.sh \
  || { echo "NG: 準備 H に失敗"; exit 1; }
rm -rf "${H}"

git init -q && git -c protocol.file.allow=always submodule add -q "${S}" tool \
  && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写しとサブモジュールの準備に失敗"; exit 1; }

cat > "${D}/worker.sh" <<'EOF'
printf '%s\n' '# tool（開発役が書き換えた）' > tool/README.md
git -C tool -c user.name=t -c user.email=t@example.invalid commit -qam x
touch fixed.txt
EOF

SAMPLE_CLI_FULL=1 PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  "${KANTOKU}" fix --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:sh ${D}/worker.sh" > "${D}/out.txt" 2> "${D}/err.txt"
code=$?
echo "exit=${code}"

ok=1

if [ "${code}" -ne 0 ]; then
  echo "NG: kantoku fix の終了コードが 0 でない: ${code}"
  ok=0
fi

nonempty="$(grep -v '^[[:space:]]*$' "${D}/out.txt")"
last="$(printf '%s\n' "${nonempty}" | tail -n 1)"
case "${last}" in
  "判定: merge してよい"*) ;;
  *)
    echo "NG: 標準出力の最後の空でない行が「判定: merge してよい」で始まらない: ${last}"
    ok=0
    ;;
esac

n="$(printf '%s\n' "${nonempty}" | wc -l | tr -d ' ')"
before="$(printf '%s\n' "${nonempty}" | head -n "$((n - 1))")"
if ! printf '%s\n' "${before}" | grep -F 'tool/README.md' | grep -F '+1' | grep -qF -- '-1'; then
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
