#!/usr/bin/env bash
# daihon-check: script-mark-reset/s1-c2
# def-hash: sha256:7b1771e0ba098b4d75baec0560fe8d2aff0b5aee9322de90b0114adc8dfce2c3
# s1-c1 と同じ準備（印を外す書き方の 2 個と、目印に値を付けるだけの 1 個）を作り、
# 目印の付いた所から --no-record の見張りを打つ。記録（session-start.json）が変わらず、
# s2-c2 と s2-c3 が走らせられないと出ることを確かめる。
# 外す書き方の文字列は、このスクリプト自身が検査に引っかからないよう、分けてつないで作る。

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for c in kantoku daihon jq git; do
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

# 外す書き方（分けてつなぐ）
U="un""set"
AG="DAIHON_""AGENT"
IR="GEKIDAN_""INSIDE_RUN"

# --- 偽の強いモデル（script-keep-mark の s1-c1 と同じ作り。準備で good だけ使う）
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

IDS="s2-c2 s2-c3 s2-c4"
OFF_IDS="s2-c2 s2-c3"

# --- 見本の写しを作り、s2-c2 から s2-c4 を足す
cp -R "${ROOT}/Daihon/examples/v2" "${D}/w" || { echo "NG: 見本の写しを作れない"; exit 1; }
cd "${D}/w" || { echo "NG: 写しに入れない"; exit 1; }
i=1
for w in 赤 青 黄; do
  i=$((i + 1))
  printf '%s\n' "- [auto] s2-c${i}: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する ${w} → 終了コード 0 で終わる ${w}" >> daihon/scenarios/session-start.md
done
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写しの準備に失敗"; exit 1; }

# --- 準備の見張り: FAKE_MODE=good で 3 個を passed にする
FAKE_MODE=good KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" \
  PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --once --scenario session-start --force --json > "${D}/prep.json" 2> "${D}/prep-err.txt"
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

# --- 置いてある 3 個のスクリプトの本文を置き換える（先頭 3 行は残す）
for id in ${IDS}; do
  case "${id}" in
    s2-c2) line="${U} ${AG}" ;;
    s2-c3) line="${U} ${IR}" ;;
    s2-c4) line="${AG}=outer-test true" ;;
  esac
  f="${SD}/${id}.sh"
  head -n 3 "${f}" > "${f}.new"
  printf '%s\n' "${line}" "touch \"${D}/ran/${id}\"" "echo ok" >> "${f}.new"
  mv "${f}.new" "${f}"
done

# --- 目印の付いた所から、記録を変えずに走らせる口を打つ
cp "${STATE}" "${D}/st0.json"
DAIHON_AGENT=outer-test PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --once --scenario session-start --no-model --no-record > "${D}/out.txt" 2> "${D}/err.txt"
echo "kantoku watch --no-record exit=$?"
cp "${STATE}" "${D}/st1.json"

ok=1
fail() { echo "NG: $1"; ok=0; }

# --- 期待 1: st0.json と st1.json の中身が同じ
if ! cmp -s "${D}/st0.json" "${D}/st1.json"; then
  fail "--no-record の見張りの前後で session-start.json の中身が変わった"
fi

# --- 期待 2: out.txt で s2-c2 と s2-c3 が走らせられないと出る
for id in ${OFF_IDS}; do
  lines="$(grep -F "${id}" "${D}/out.txt")"
  echo "${id} の行: $(printf '%s' "${lines}" | tr '\n' ' ')"
  if ! printf '%s\n' "${lines}" | grep -Eq '走らせ(られ)?ない|走らせず|実行できない|実行しない'; then
    fail "out.txt で ${id} が走らせられないと出ない"
  fi
done

if [ "${ok}" -ne 1 ]; then
  { echo "--- out.txt"; head -c 4000 "${D}/out.txt"; echo; echo "--- err.txt"; tail -n 20 "${D}/err.txt"; } >&2
  exit 1
fi
echo "通った: --no-record の見張りの前後で記録は同じで、s2-c2 と s2-c3 は走らせられないと出た"
exit 0
