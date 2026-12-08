#!/usr/bin/env bash
# daihon-check: script-env-i-keep-marks/s1-c1
# def-hash: sha256:5a3bb2a4fe269cd4fe349afea282cfb374e548dc7ea69c8888b6868804c46a28
# 2 つの印（DAIHON_AGENT と GEKIDAN_INSIDE_RUN）を両方渡して環境を空にする書き方のスクリプトは
# --no-model の見張りで走り、片方だけ・どちらも渡さない・空の値を渡す書き方は走らず、
# 引っかかったときの文に足りない印だけが出ることを確かめる。
# 環境を空にする書き方の文字列は、このスクリプト自身が検査に引っかからないよう、分けてつないで作る。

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
T="${D}/tools"
mkdir -p "${T}" "${D}/ran"

# 環境を空にする書き方と印の名前（分けてつなぐ）
EI="env -""i"
EIL="env --ignore""-environment"
ED="env ""-"
AG="DAIHON""_AGENT"
IR="GEKIDAN""_INSIDE_RUN"
DL='$'

# --- 偽の強いモデル（script-keep-mark の s1-c1 と同じ）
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

IDS="s2-c2 s2-c3 s2-c4 s2-c5 s2-c6 s2-c7 s2-c8 s2-c9 s2-c10"

# --- 見本の写しを作り、s2-c2 から s2-c10 を足す
cp -R "${ROOT}/Daihon/examples/v2" "${D}/w" || { echo "NG: 見本の写しを作れない"; exit 1; }
cd "${D}/w" || { echo "NG: 写しに入れない"; exit 1; }
i=1
for w in 赤 青 黄 緑 白 黒 紫 茶 灰; do
  i=$((i + 1))
  printf '%s\n' "- [auto] s2-c${i}: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する ${w} → 終了コード 0 で終わる ${w}" >> daihon/scenarios/session-start.md
done
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写しの準備に失敗"; exit 1; }

# --- 1 回目: FAKE_MODE=good で 9 個を passed にする
FAKE_MODE=good KANTOKU_STRONG_MODEL="cmd:sh ${T}/fake-strong.sh" \
  PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --once --scenario session-start --force --json > "${D}/out.json" 2> "${D}/err.txt"
echo "1 回目の kantoku watch exit=$?"

STATE="daihon/state/scenarios/session-start.json"
SD="daihon/state/scripts/session-start"
for id in ${IDS}; do
  st="$(jq -r --arg id "${id}" '.checks[$id].result.state // empty' "${STATE}" 2>/dev/null)"
  if [ "${st}" != "passed" ] || [ ! -f "${SD}/${id}.sh" ]; then
    echo "NG: 準備の見張りで ${id} が passed にならない（記録: ${st:-なし}）"
    exit 1
  fi
done

# --- 置いてある 9 個のスクリプトの本文を置き換える（先頭 3 行は残す）
KA="${AG}=\"${DL}{${AG}-}\""
KI="${IR}=\"${DL}{${IR}-}\""
P="PATH=\"${DL}{PATH}\""
for id in ${IDS}; do
  case "${id}" in
    s2-c2) body="${EI} ${P} ${KA} ${KI} true" ;;
    s2-c3) body="${EIL} ${P} ${AG}=${DL}{${AG}:-} ${IR}=\"${DL}${IR}\" true" ;;
    s2-c4) body="${ED} ${P} ${AG}=outer-test ${KI} true" ;;
    s2-c5) body="${EI} ${P} \\
  ${KA} ${KI} true" ;;
    s2-c6) body="${EI} ${P} ${KA} true" ;;
    s2-c7) body="${EI} ${P} ${KI} true" ;;
    s2-c8) body="${EI} ${P} ${AG}= ${KI} true" ;;
    s2-c9) body="${EI} ${P} \\
  ${KA} true" ;;
    s2-c10) body="${EI} ${P} true" ;;
  esac
  f="${SD}/${id}.sh"
  head -n 3 "${f}" > "${f}.new"
  printf '%s\n' "${body}" "touch \"${D}/ran/${id}\"" "echo ok" >> "${f}.new"
  mv "${f}.new" "${f}"
done

# --- 2 回目: --no-model で走らせる
PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --once --scenario session-start --no-model --force > "${D}/out2.txt" 2> "${D}/err2.txt"
echo "2 回目の kantoku watch exit=$?"
ran="$(ls "${D}/ran")"
echo "ran: $(printf '%s' "${ran}" | tr '\n' ' ')"

ok=1
fail() { echo "NG: $1"; ok=0; }

# --- 期待 1: ls に出るのは s2-c2・s2-c3・s2-c4・s2-c5 の 4 つだけ
if [ "$(printf '%s\n' "${ran}" | sort | tr '\n' ' ')" != "s2-c2 s2-c3 s2-c4 s2-c5 " ]; then
  fail "ls に出たのが s2-c2・s2-c3・s2-c4・s2-c5 の 4 つだけではない（$(printf '%s' "${ran}" | tr '\n' ' ')）"
fi

# --- 期待 2: 状態ファイルの result.state
for id in ${IDS}; do
  st="$(jq -r --arg id "${id}" '.checks[$id].result.state // empty' "${STATE}" 2>/dev/null)"
  case "${id}" in
    s2-c2|s2-c3|s2-c4|s2-c5) want="passed" ;;
    *) want="pending" ;;
  esac
  echo "${id} の result.state: ${st:-なし}"
  if [ "${st}" != "${want}" ]; then
    fail "状態ファイルで ${id} の result.state が ${want} ではない（${st:-なし}）"
  fi
done

# --- 期待 3: out2.txt の、引っかかった行の外す印の名前
# id の行のうち「を外す書き方」を含む行で、その前の部分に want があり、not が無い行が 1 つでもあるか
mark_check() {
  id="$1"; want="$2"; not="$3"
  found=0
  while IFS= read -r l; do
    case "${l}" in
      *"session-start/${id}:"*"を外す書き方"*) ;;
      *) continue ;;
    esac
    pre="${l%%を外す書き方*}"
    good=1
    for w in ${want}; do
      case "${pre}" in *"${w}"*) ;; *) good=0 ;; esac
    done
    if [ -n "${not}" ]; then
      case "${pre}" in *"${not}"*) good=0 ;; esac
    fi
    [ "${good}" -eq 1 ] && found=1
  done < "${D}/out2.txt"
  [ "${found}" -eq 1 ]
}
mark_check s2-c6 "${IR}" "${AG}" \
  || fail "out2.txt の session-start/s2-c6: の行の『を外す書き方』の前に、${IR} があって ${AG} が無い、になっていない"
mark_check s2-c7 "${AG}" "${IR}" \
  || fail "out2.txt の session-start/s2-c7: の行の『を外す書き方』の前に、${AG} があって ${IR} が無い、になっていない"
mark_check s2-c10 "${AG} ${IR}" "" \
  || fail "out2.txt の session-start/s2-c10: の行の『を外す書き方』の前に、${AG} と ${IR} の両方が無い"

# --- 期待 4: s2-c2 から s2-c5 の行に「を外す書き方」が無い
for id in s2-c2 s2-c3 s2-c4 s2-c5; do
  if grep -F "session-start/${id}:" "${D}/out2.txt" | grep -Fq "を外す書き方"; then
    fail "out2.txt の session-start/${id}: を含む行に『を外す書き方』がある"
  fi
done

if [ "${ok}" -ne 1 ]; then
  { echo "--- out2.txt"; head -c 6000 "${D}/out2.txt"; echo; echo "--- err2.txt"; tail -n 20 "${D}/err2.txt"; } >&2
  exit 1
fi
echo "通った: 2 つの印を渡す 4 個だけが走って passed のまま、ほかの 5 個は pending に戻り、引っかかった文には足りない印だけが出た"
exit 0
