#!/usr/bin/env bash
# daihon-check: judge-select/s2-c1
# def-hash: sha256:5bc99d738d9781da3d07f980140795d286569cf1ef9b271706b672c435c808f6
# 判定モデルを off にして KANTOKU_STRONG_MODEL=claude で見張ると、s2-c1 は強いモデルで確かめられ（recorded_by: model）、
# model_calls が 1 以上、スクリプトのある s1-c1/s1-c2 には強いモデルを使わない。
# 本物のモデルは呼ばない: 一時フォルダに偽の `claude` を置く。偽の claude は頼みを標準入力から読み
# （引数からは読まない）、頼みの中の「チェック <id>:」の行から呼ばれたチェックを 1 行ずつ記録し、通ったという所見だけを返す。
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

# 偽の claude（${F}）。頼みは標準入力から読む。「チェック <id>:」の行の id を 1 行ずつ記録し、所見だけ返して 0 で終わる。
F="${d}/fakebin"
mkdir -p "${F}"
cat >"${F}/claude" <<'FAKE'
#!/usr/bin/env bash
prompt="$(cat)"
printf '%s\n' "${prompt}" | grep -o 'チェック [A-Za-z0-9_-]*:' | sed -e 's/^チェック //' -e 's/:$//' >>"${FAKE_CLAUDE_LOG}"
printf '%s\n' '{"type":"result","subtype":"success","is_error":false,"result":"KANTOKU_VERIFY_RESULT: passed\nKANTOKU_VERIFY_SUMMARY: 偽の強いモデルが確かめた"}'
exit 0
FAKE
chmod +x "${F}/claude"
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
KANTOKU_STRONG_MODEL=claude PATH="${F}:${sample}:${PATH}" \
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
if [ "${rb}" != "model" ]; then
  echo "NG: s2-c1 の recorded_by が model でない（recorded_by = ${rb}、via = $(field s2-c1 via)）"; fail=1
fi

mc="$(jq -r '.model_calls // 0' "${out}")"
if ! [ "${mc}" -ge 1 ] 2>/dev/null; then
  echo "NG: model_calls が 1 以上でない（${mc}）"; fail=1
fi

if ! grep -qx "s2-c1" "${FAKE_CLAUDE_LOG}"; then
  echo "NG: 偽の claude の記録に s2-c1 が無い（記録: $(tr '\n' ' ' <"${FAKE_CLAUDE_LOG}")）"; fail=1
fi
for c in s1-c1 s1-c2; do
  if grep -qx "${c}" "${FAKE_CLAUDE_LOG}"; then
    echo "NG: スクリプトのある ${c} で強いモデルが呼ばれた（偽の claude の記録に ${c} がある）"; fail=1
  fi
done

exit "${fail}"
