#!/usr/bin/env bash
# daihon-check: judge-select/s2-c1
# def-hash: sha256:0ce0e09b6111e980d5b9eaf7c88f25c2c93a7e9f49115cdc20d35364311a4f66
# 判定モデルを off にして KANTOKU_STRONG_MODEL=claude で見張ると、s2-c1 は強いモデルで確かめられ（recorded_by: model）、
# model_calls が 1 以上、スクリプトのある s1-c1/s1-c2 には強いモデルを使わない。
# 本物のモデルは呼ばない: 一時フォルダに決め打ちの `claude`（所見を返すだけで、スクリプトの下書きは書かない）を置き、
# PATH の先頭に足す。呼ばれた回数と、どのチェックで呼ばれたかを記録して確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

if ! command -v kantoku >/dev/null 2>&1; then
  echo "kantoku が見つからない"; exit 77
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が見つからない"; exit 77
fi
src="${HOME}/Gekidan/Daihon/examples/v2"
sample="${HOME}/Gekidan/Daihon/examples/sample-project"
if [ ! -d "${src}" ] || [ ! -d "${sample}" ]; then
  echo "Daihon の見本が見つからない"; exit 77
fi

base="${HOME}/Gekidan/.tmp"
if [ -d "${base}" ]; then
  d="$(mktemp -d "${base}/judge-select-s2c1.XXXXXX")"
else
  d="$(mktemp -d)"
fi
trap 'rm -rf "${d}"' EXIT

# 決め打ちの強いモデル（claude CLI の代わり）。呼ばれたら、プロンプトの「チェック sX-cY」を記録して所見だけ返す。
fake="${d}/fakebin"
mkdir -p "${fake}"
cat >"${fake}/claude" <<'EOF'
#!/usr/bin/env bash
prompt="${!#}"
id="$(printf '%s\n' "${prompt}" | grep -o 'チェック s[0-9]*-c[0-9]*' | head -n 1 | sed 's/^チェック //')"
printf '%s\n' "${id:-unknown}" >>"${FAKE_CLAUDE_LOG}"
printf '%s\n' '{"type":"result","subtype":"success","is_error":false,"result":"KANTOKU_VERIFY_RESULT: passed\nKANTOKU_VERIFY_SUMMARY: 決め打ちの強いモデルが確かめた"}'
EOF
chmod +x "${fake}/claude"
export FAKE_CLAUDE_LOG="${d}/claude-calls.txt"
: >"${FAKE_CLAUDE_LOG}"

# 準備（s1-c1 と同じ: 見本を写して git にする）
w="${d}/try-judge-select"
cp -R "${src}" "${w}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || { echo "NG: 写した先に入れない"; exit 1; }
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: git の準備に失敗した"; exit 1; }

# このチェックの操作
if ! kantoku judge --root . --use off >"${d}/judge-off.txt" 2>&1; then
  echo "NG: kantoku judge --use off が失敗した（$(head -n 1 "${d}/judge-off.txt")）"; exit 1
fi

out="${d}/out.json"
KANTOKU_STRONG_MODEL=claude PATH="${fake}:${sample}:${PATH}" \
  kantoku watch --root . --once --scenario session-start --force --json >"${out}" 2>"${d}/err.txt"
code=$?

if ! kantoku judge --root . --use local >"${d}/judge-local.txt" 2>&1; then
  echo "NG: kantoku judge --use local で戻せない（$(head -n 1 "${d}/judge-local.txt")）"; exit 1
fi

if ! jq -e . "${out}" >/dev/null 2>&1; then
  echo "NG: kantoku watch の出力が JSON でない（終了コード ${code}、$(head -n 1 "${d}/err.txt")）"; exit 1
fi

fail=0
field() { jq -r --arg c "$1" --arg f "$2" '[.checks[] | select(.scenario=="session-start" and .check==$c)][0] // {} | .[$f] // "なし" | tostring' "${out}"; }

rb="$(field s2-c1 recorded_by)"
via="$(field s2-c1 via)"
if [ "${rb}" != "model" ]; then
  echo "NG: s2-c1 の recorded_by が model でない（recorded_by = ${rb}、via = ${via}）"; fail=1
fi

mc="$(jq -r '.model_calls // 0' "${out}")"
if ! [ "${mc}" -ge 1 ] 2>/dev/null; then
  echo "NG: model_calls が 1 以上でない（${mc}）"; fail=1
fi

for c in s1-c1 s1-c2; do
  v="$(field "${c}" via)"
  r="$(field "${c}" recorded_by)"
  if [ "${r}" = "model" ] || [ "${v}" = "model" ] || [ "${v}" = "strong" ]; then
    echo "NG: スクリプトのある ${c} に強いモデルを使っている（via = ${v}、recorded_by = ${r}）"; fail=1
  fi
  if grep -qx "${c}" "${FAKE_CLAUDE_LOG}"; then
    echo "NG: スクリプトのある ${c} で強いモデルが呼ばれた"; fail=1
  fi
done

if ! grep -qx "s2-c1" "${FAKE_CLAUDE_LOG}"; then
  echo "NG: s2-c1 で強いモデルが呼ばれていない（呼ばれたチェック: $(tr '\n' ' ' <"${FAKE_CLAUDE_LOG}")）"; fail=1
fi

exit "${fail}"
