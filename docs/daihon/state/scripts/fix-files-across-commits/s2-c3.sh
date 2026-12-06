#!/usr/bin/env bash
# daihon-check: fix-files-across-commits/s2-c3
# def-hash: sha256:330c7ff279b35808f32e99571b69b5eed0f921a9c08482ddd710713944b0d955
# 修正ループの前から commit していない変更があった文書とテストが、締めで「ループの前から」の別の行に
# HEAD と比べた行数つきで出て、開発役が変えた一覧（changed_existing）は始めた時点と比べて決まることを確かめる。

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
printf '%s\n' 'test 3 = 3' > tests/test_cli.sh
touch fixed.txt
EOF

# 写しを作って準備する（引数: 写しの場所）
prepare() {
  w="$1"
  cp -R "${ROOT}/Daihon/examples/v2" "${w}" || return 1
  mkdir -p "${w}/docs" "${w}/tests" || return 1
  printf '%s\n' '# demo' '引き継ぎ先は 1 つだけ指定できる' > "${w}/README.md" || return 1
  printf '%s\n' '使い方の説明' > "${w}/docs/usage.md" || return 1
  printf '%s\n' 'test 1 = 1' > "${w}/tests/test_cli.sh" || return 1
  ( cd "${w}" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base ) || return 1
  # 修正ループの前の commit していない変更
  printf '%s\n' '人が足した 1 行' >> "${w}/docs/usage.md" || return 1
  printf '%s\n' 'test 2 = 2' > "${w}/tests/test_cli.sh" || return 1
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
mark="$(printf '%s\n' "${before}" | grep -nF 'ループの前から' | head -n 1 | cut -d: -f1)"
if [ -z "${mark}" ]; then
  echo "NG: 判定の行より前に「ループの前から」を含む行が無い"
  ok=0
else
  below="$(printf '%s\n' "${nonempty}" | tail -n "+${mark}")"
  if ! printf '%s\n' "${below}" | grep -F 'docs/usage.md' | grep -F '+1' | grep -qF -- '-0'; then
    echo "NG: 「ループの前から」の行から下に docs/usage.md と +1 と -0 を含む行が無い"
    ok=0
  fi
  if ! printf '%s\n' "${below}" | grep -F 'tests/test_cli.sh' | grep -F '+1' | grep -qF -- '-1'; then
    echo "NG: 「ループの前から」の行から下に tests/test_cli.sh と +1 と -1 を含む行が無い"
    ok=0
  fi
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

got="$(jq -c '{dev: [.changed_existing[] | {path, added, removed}] | sort_by(.path), before: [.changed_before_loop[] | {path, kind, added, removed}] | sort_by(.path)}' "${D}/out.json" 2>&1)"
want='{"dev":[{"path":"README.md","added":1,"removed":1},{"path":"tests/test_cli.sh","added":1,"removed":1}],"before":[{"path":"docs/usage.md","kind":"doc","added":1,"removed":0},{"path":"tests/test_cli.sh","kind":"test","added":1,"removed":1}]}'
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
