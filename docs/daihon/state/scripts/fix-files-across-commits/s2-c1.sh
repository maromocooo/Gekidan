#!/usr/bin/env bash
# daihon-check: fix-files-across-commits/s2-c1
# def-hash: sha256:5ae8acdfcf03f688d90fce1a2daf9ed2a25f15c51633b26dd8213b221eec6363
# 開発役が前からある文書を試行の中で commit して書き換え、別の文書を commit せずに書き換えたとき、
# 締めの「開発役が変えた前からある文書とテスト」に両方が修正ループを始めた時点と比べた行数で出ることを確かめる。

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for c in kantoku jq git; do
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

cat > "${D}/worker.sh" <<'EOF'
printf '%s\n' '# demo' '引き継ぎ先はいくつでも指定できる' > README.md
git add README.md && git -c user.name=t -c user.email=t@example.invalid commit -qm x
printf '%s\n' '開発役が足した 1 行目' '開発役が足した 2 行目' >> docs/usage.md
touch fixed.txt
EOF

# 写しを作って準備する（引数: 写しの場所）
prepare() {
  w="$1"
  cp -R "${ROOT}/Daihon/examples/v2" "${w}" || return 1
  mkdir -p "${w}/docs" || return 1
  printf '%s\n' '# demo' '引き継ぎ先は 1 つだけ指定できる' > "${w}/README.md" || return 1
  printf '%s\n' '使い方の説明' > "${w}/docs/usage.md" || return 1
  ( cd "${w}" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base )
}

ok=1

# 1 回目（文字の出力）
prepare "${D}/w" || { echo "NG: 1 回目の写しの準備に失敗"; exit 1; }
( cd "${D}/w" && SAMPLE_CLI_FULL=1 PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:sh ${D}/worker.sh" > "${D}/out.txt" 2> "${D}/err.txt" )
code1=$?
echo "exit1=${code1}"

if [ "${code1}" -ne 0 ]; then
  echo "NG: 1 回目の kantoku fix の終了コードが 0 でない: ${code1}"
  ok=0
fi

nonempty="$(grep -v '^[[:space:]]*$' "${D}/out.txt")"
last="$(printf '%s\n' "${nonempty}" | tail -n 1)"
case "${last}" in
  "判定: merge してよい"*) ;;
  *)
    echo "NG: 1 回目の標準出力の最後の空でない行が「判定: merge してよい」で始まらない: ${last}"
    ok=0
    ;;
esac

n="$(printf '%s\n' "${nonempty}" | wc -l | tr -d ' ')"
before="$(printf '%s\n' "${nonempty}" | head -n "$((n - 1))")"
if ! printf '%s\n' "${before}" | grep -F 'README.md' | grep -F '+1' | grep -qF -- '-1'; then
  echo "NG: 判定の行より前に README.md と +1 と -1 を含む行が無い"
  ok=0
fi
if ! printf '%s\n' "${before}" | grep -F 'docs/usage.md' | grep -F '+2' | grep -qF -- '-0'; then
  echo "NG: 判定の行より前に docs/usage.md と +2 と -0 を含む行が無い"
  ok=0
fi

# 2 回目（--json）
prepare "${D}/w2" || { echo "NG: 2 回目の写しの準備に失敗"; exit 1; }
( cd "${D}/w2" && SAMPLE_CLI_FULL=1 PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:sh ${D}/worker.sh" --json > "${D}/out.json" 2> "${D}/err2.txt" )
code2=$?
echo "exit2=${code2}"

if [ "${code2}" -ne 0 ]; then
  echo "NG: 2 回目（--json）の kantoku fix の終了コードが 0 でない: ${code2}"
  ok=0
fi

got="$(jq -c '[.changed_existing[] | {path, kind, added, removed}] | sort_by(.path)' "${D}/out.json" 2>&1)"
want='[{"path":"README.md","kind":"doc","added":1,"removed":1},{"path":"docs/usage.md","kind":"doc","added":2,"removed":0}]'
echo "jq=${got}"
if [ "${got}" != "${want}" ]; then
  echo "NG: jq の出力が期待と違う: ${got}"
  ok=0
fi

if [ "${ok}" -ne 1 ]; then
  echo "--- 1 回目の標準出力 ---"
  cat "${D}/out.txt"
  echo "--- 1 回目の標準エラー（末尾） ---"
  tail -n 20 "${D}/err.txt"
  echo "--- 2 回目の標準エラー（末尾） ---"
  tail -n 20 "${D}/err2.txt"
  exit 1
fi

exit 0
