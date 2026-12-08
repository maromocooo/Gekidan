#!/usr/bin/env bash
# daihon-check: script-env-i-keep-marks/s1-c2
# def-hash: sha256:75235aff610b9d550383d340fd6e7d5d8d7a995098a5d3dc8228c4ae1e556979
# 印の付いた所から --no-record で走らせたとき、2 つの印を渡して環境を空にする書き方のスクリプトは走り、
# 片方（GEKIDAN_INSIDE_RUN）を渡さない書き方は走らずに理由が出て、記録は変わらないことを確かめる。
# 環境を空にする書き方の文字列は、このスクリプト自身が検査に引っかからないよう、分けてつないで作る。

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for c in kantoku jq git cmp; do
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
T="${D}/tools"
mkdir -p "${T}" "${D}/ran"

# 環境を空にする書き方と印の名前（分けてつなぐ）
EI="env -""i"
AG="DAIHON""_AGENT"
IR="GEKIDAN""_INSIDE_RUN"
DL='$'

# --- 偽の強いモデル（script-keep-mark の s1-c1 と同じ作りで、書くのは良い本文だけ）
cat > "${T}/fake-strong.sh" <<'EOF'
#!/bin/sh
prompt=$(cat)
dir="$(dirname "$0")/prompts"
mkdir -p "$dir"
n=$(ls "$dir" | wc -l | tr -d ' ')
n=$((n + 1))
printf '%s\n' "$prompt" > "$dir/$(printf '%04d' "$n").txt"
case "$prompt" in
  *KANTOKU_VERIFY_RESULT*)
    draft=$(printf '%s\n' "$prompt" | sed -n 's/^- 書く場所（リポジトリのルートから）: //p' | head -n 1)
    mkdir -p "$(dirname "$draft")"
    body='set -euo pipefail; echo ok'
    { echo '#!/usr/bin/env bash'
      printf '%s\n' "$prompt" | grep -E '^# (daihon-check|def-hash):' | head -n 2
      printf '%s\n' "$body"; } > "$draft"
    echo 'KANTOKU_VERIFY_RESULT: passed'
    echo 'KANTOKU_VERIFY_SUMMARY: fake: wrote a script' ;;
  *)
    echo 'KANTOKU_SUMMARY: fake: changed nothing' ;;
esac
EOF

IDS="s2-c2 s2-c3"

# --- 見本の写しを作り、s2-c2 と s2-c3 を足す
cp -R "${ROOT}/Daihon/examples/v2" "${D}/w" || { echo "NG: 見本の写しを作れない"; exit 1; }
cd "${D}/w" || { echo "NG: 写しに入れない"; exit 1; }
i=1
for w in 赤 青; do
  i=$((i + 1))
  printf '%s\n' "- [auto] s2-c${i}: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する ${w} → 終了コード 0 で終わる ${w}" >> daihon/scenarios/session-start.md
done
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写しの準備に失敗"; exit 1; }

# --- 準備の見張り: FAKE_MODE=good で 2 個を passed にする
FAKE_MODE=good KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" \
  PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --once --scenario session-start --force --json > "${D}/out.json" 2> "${D}/err.txt"
echo "準備の kantoku watch exit=$?"

STATE="daihon/state/scenarios/session-start.json"
SD="daihon/state/scripts/session-start"
for id in ${IDS}; do
  st="$(jq -r --arg id "${id}" '.checks[$id].result.state // empty' "${STATE}" 2>/dev/null)"
  if [ "${st}" != "passed" ] || [ ! -f "${SD}/${id}.sh" ]; then
    echo "NG: 準備の見張りで ${id} が passed にならない（記録: ${st:-なし}）"
    exit 1
  fi
done

# --- 置いてある 2 個のスクリプトの本文を置き換える（先頭 3 行は残す）
#     s2-c2 は 2 つの印を両方渡す、s2-c3 は DAIHON_AGENT だけを渡す（s1-c1 の s2-c6 と同じ）
KA="${AG}=\"${DL}{${AG}-}\""
KI="${IR}=\"${DL}{${IR}-}\""
P="PATH=\"${DL}{PATH}\""
for id in ${IDS}; do
  case "${id}" in
    s2-c2) body="${EI} ${P} ${KA} ${KI} true" ;;
    s2-c3) body="${EI} ${P} ${KA} true" ;;
  esac
  f="${SD}/${id}.sh"
  head -n 3 "${f}" > "${f}.new"
  printf '%s\n' "${body}" "touch \"${D}/ran/${id}\"" "echo ok" >> "${f}.new"
  mv "${f}.new" "${f}"
done

# --- 印の付いた所から、記録を変えずに走らせる口を打つ
cp "${STATE}" "${D}/st0.json" || { echo "NG: 状態ファイルを写せない"; exit 1; }
DAIHON_AGENT=outer-test GEKIDAN_INSIDE_RUN=outer-x \
  PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --once --scenario session-start --no-model --no-record > "${D}/out3.txt" 2> "${D}/err3.txt"
echo "--no-record の kantoku watch exit=$?"
ran="$(ls "${D}/ran")"
echo "ran: $(printf '%s' "${ran}" | tr '\n' ' ')"
cp "${STATE}" "${D}/st1.json" || { echo "NG: 状態ファイルを写せない（あと）"; exit 1; }

ok=1
fail() { echo "NG: $1"; ok=0; }

# --- 期待 1: ls に出るのは s2-c2 だけ
if [ "$(printf '%s\n' "${ran}" | sort | tr '\n' ' ')" != "s2-c2 " ]; then
  fail "ls に出たのが s2-c2 だけではない（$(printf '%s' "${ran}" | tr '\n' ' ')）"
fi

# --- 期待 2: out3.txt で s2-c3 が走らせられないと出て、理由に GEKIDAN_INSIDE_RUN を外す書き方であることがある
found=0
while IFS= read -r l; do
  case "${l}" in
    *"session-start/s2-c3:"*"走らせ"*"を外す書き方"*) ;;
    *) continue ;;
  esac
  case "${l}" in *"走らせていない"*|*"走らせられない"*) ;; *) continue ;; esac
  pre="${l%%を外す書き方*}"
  case "${pre}" in *"${IR}"*) found=1 ;; esac
done < "${D}/out3.txt"
if [ "${found}" -ne 1 ]; then
  fail "out3.txt に、s2-c3 を走らせていないことと、理由に ${IR} を外す書き方であることを示す行が無い"
fi

# --- 期待 3: st0.json と st1.json の中身が同じ
if ! cmp -s "${D}/st0.json" "${D}/st1.json"; then
  fail "st0.json と st1.json の中身が違う（--no-record で記録が変わった）"
fi

if [ "${ok}" -ne 1 ]; then
  { echo "--- out3.txt"; head -c 6000 "${D}/out3.txt"; echo; echo "--- err3.txt"; tail -n 20 "${D}/err3.txt"; } >&2
  exit 1
fi
echo "通った: 2 つの印を渡す s2-c2 だけが走り、s2-c3 は ${IR} を外す書き方として走らず、記録は変わらなかった"
exit 0
