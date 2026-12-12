#!/usr/bin/env bash
# daihon-check: kantoku-prompt-not-arg/s4-c1
# def-hash: sha256:6d7a50b0bcdc2e2226ee76997780618b7bd7af469fe022243d5c5e777f8d53f9
# 強いモデルへの初回の検証の依頼文の「スクリプトの決まり」に、偽のエージェントは頼みを標準入力から読む決まりが入っているかを見る。
set -u

ROOT="$(pwd)"
PATH="${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"
export PATH

if ! command -v kantoku >/dev/null 2>&1; then
  echo "kantoku が見つからないので実行できない" >&2
  exit 77
fi
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "Daihon/examples/v2 が無いので実行できない" >&2
  exit 77
fi

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT
W="${D}/w"

cp -R "${ROOT}/Daihon/examples/v2" "${W}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${W}" || { echo "NG: 写しに入れない"; exit 1; }
printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha と sample-cli init beta を実行し、sample-cli list を実行する → alpha と beta が 1 行ずつ出る' >> daihon/scenarios/session-start.md
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: 写しの git の準備ができない"; exit 1; }

# 偽の強いモデル: 標準入力の依頼文をそのまま prompt.txt に写し、スクリプトを書かずに 0 で終わる
printf '%s\n' "cat > \"${D}/prompt.txt\"" 'exit 0' > "${D}/fake.sh"

KANTOKU_STRONG_MODEL="cmd:sh ${D}/fake.sh" kantoku watch --root . --once --scenario session-start --force > "${D}/out.txt" 2>&1 || true

P="${D}/prompt.txt"
if [ ! -s "${P}" ]; then
  echo "NG: 偽の強いモデルに依頼文が渡らなかった（prompt.txt が無いか空）"
  exit 1
fi

result="$(awk '
  BEGIN { found = 0; stdin_ok = 0; arg_ok = 0; place_ok = 0; ng_ok = 0; pending = 0 }
  {
    line = $0
    if (!found) {
      if (index(line, "スクリプトの決まり") == 1) { found = 1 }
      next
    }
    if (pending) {
      if (index(line, "引数") > 0) { arg_ok = 1 }
      pending = 0
    }
    if (substr(line, 1, 2) == "- ") {
      if (index(line, "標準入力") > 0 && index(line, "偽") > 0) {
        stdin_ok = 1
        if (index(line, "引数") > 0) { arg_ok = 1 } else { pending = 1 }
      }
      if (index(line, "NG:") > 0) { ng_ok = 1 }
    }
    if (index(line, "- 書く場所（リポジトリのルートから）: ") == 1) { place_ok = 1 }
  }
  END { printf "%d %d %d %d %d\n", found, stdin_ok, arg_ok, place_ok, ng_ok }
' "${P}")"

set -- ${result}
found="${1}"; stdin_ok="${2}"; arg_ok="${3}"; place_ok="${4}"; ng_ok="${5}"

if [ "${found}" != 1 ]; then
  echo "NG: 依頼文に「スクリプトの決まり」で始まる行が無い"
  exit 1
fi
if [ "${stdin_ok}" != 1 ]; then
  echo "NG: スクリプトの決まりの後ろに、- で始まり「標準入力」と「偽」をどちらも含む行が無い"
  exit 1
fi
if [ "${arg_ok}" != 1 ]; then
  echo "NG: 標準入力と偽を含む行にも、そのすぐ下の行にも「引数」が無い"
  exit 1
fi
if [ "${place_ok}" != 1 ]; then
  echo "NG: スクリプトの決まりの後ろに「- 書く場所（リポジトリのルートから）: 」で始まる行が無い"
  exit 1
fi
if [ "${ng_ok}" != 1 ]; then
  echo "NG: スクリプトの決まりの後ろに、- で始まり NG: を含む行が無い"
  exit 1
fi
exit 0
