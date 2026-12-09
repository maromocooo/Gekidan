#!/usr/bin/env bash
# daihon-check: gekidan-status/s1-c1
# def-hash: sha256:126fd1f1c08fdf75cb2ecdaa0cf1bcab471eff5b371111994199ba7c791f4040
# 入口 gekidan を自分用の置き場（.tmp/gekidan-target）でビルドし、
# プロジェクトの登録・一覧・外す・断る・置き場を確かめる。
set -u

if ! command -v jq >/dev/null 2>&1; then
  echo "jq が見つからないので確かめられない"
  exit 77
fi

fail=0
ng() { echo "NG: $1"; fail=1; }

# 1. ビルド（置き場は自分用の .tmp/gekidan-target。本物の HOME のまま）
ROOT="$(pwd)"
export CARGO_TARGET_DIR="${ROOT}/.tmp/gekidan-target"
build_out="$(scripts/build-gekidan.sh 2>&1; echo "exit=$?")"
build_exit="$(printf '%s\n' "${build_out}" | tail -n 1)"
if [ "${build_exit}" != "exit=0" ]; then
  printf '%s\n' "${build_out}" | tail -n 5
  echo "NG: scripts/build-gekidan.sh が ${build_exit} で終わった（exit=0 でない）"
  exit 1
fi

G="$(scripts/tools-dir.sh)/gekidan"
if [ ! -x "${G}" ]; then
  echo "NG: ${G} が実行できる形で無い"
  exit 1
fi
if ! "${G}" --help >/dev/null 2>&1; then
  echo "NG: ${G} --help が実行できない"
  exit 1
fi

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

cp -R Daihon/examples/v2 "${D}/a"
cp -R Daihon/examples/v2 "${D}/b"
pa_phys="$(cd "${D}/a" && pwd -P)"
pb_phys="$(cd "${D}/b" && pwd -P)"

(
  export GEKIDAN_HOME="${D}/home" HOME="${D}/fakehome"
  mkdir -p "${D}/fakehome"
  "${G}" project add "${D}/a" --name app-a > "${D}/out-add-a.txt" 2>&1
  "${G}" project add "${D}/b" --name app-b > "${D}/out-add-b.txt" 2>&1
  "${G}" project list --json > "${D}/list1.json" 2> "${D}/list1.err"
  "${G}" project remove app-b > "${D}/out-rm-b.txt" 2>&1
  "${G}" project list --json > "${D}/list2.json" 2> "${D}/list2.err"
  "${G}" project add "${D}/a" --name app-a > "${D}/out-dup.txt" 2>&1
  echo "exit=$?" > "${D}/exit-dup.txt"
  "${G}" project add "${D}/nothing" --name app-x > "${D}/out-nothing.txt" 2>&1
  echo "exit=$?" > "${D}/exit-nothing.txt"
)

# 名前 n のプロジェクトがあり、その中に場所 p1 か p2 の文字列がある（配列でも名前をキーにした形でも）
JQ_HAS='
  def entries:
    [ .. | objects | select(.name? == $n) ]
    + [ .. | objects | select(has($n)) | .[$n] ];
  entries | map([ .. | strings ] | (index($p1) != null or index($p2) != null)) | any
'
JQ_NAME='
  ([ .. | objects | select(.name? == $n) ] | length > 0)
  or ([ .. | objects | select(has($n)) ] | length > 0)
'

check_has() { # file name path_logical path_physical
  jq -e --arg n "$2" --arg p1 "$3" --arg p2 "$4" "${JQ_HAS}" "$1" >/dev/null 2>&1
}
check_name() { # file name
  jq -e --arg n "$2" "${JQ_NAME}" "$1" >/dev/null 2>&1
}

# 2. 1 つ目の一覧
if ! jq -e . "${D}/list1.json" >/dev/null 2>&1; then
  ng "1 つ目の project list --json が JSON として読めない: $(head -c 200 "${D}/list1.json" "${D}/list1.err" 2>/dev/null | tr '\n' ' ')"
else
  check_has "${D}/list1.json" app-a "${D}/a" "${pa_phys}" \
    || ng "1 つ目の project list --json に、場所が \$D/a の絶対パスの app-a が無い: $(head -c 300 "${D}/list1.json" | tr '\n' ' ')"
  check_has "${D}/list1.json" app-b "${D}/b" "${pb_phys}" \
    || ng "1 つ目の project list --json に、場所が \$D/b の絶対パスの app-b が無い: $(head -c 300 "${D}/list1.json" | tr '\n' ' ')"
fi

# 3. 2 つ目の一覧（app-a だけ）
if ! jq -e . "${D}/list2.json" >/dev/null 2>&1; then
  ng "2 つ目の project list --json が JSON として読めない: $(head -c 200 "${D}/list2.json" "${D}/list2.err" 2>/dev/null | tr '\n' ' ')"
else
  check_name "${D}/list2.json" app-a \
    || ng "2 つ目の project list --json に app-a が無い"
  if check_name "${D}/list2.json" app-b; then
    ng "2 つ目の project list --json に、外したはずの app-b が残っている"
  fi
fi

# 4. 断る 2 つ
dup="$(cat "${D}/exit-dup.txt" 2>/dev/null)"
if [ -z "${dup}" ] || [ "${dup}" = "exit=0" ]; then
  ng "同じ名前 app-a の 2 回目の登録が断られない（${dup:-exit 不明}）"
fi
nothing="$(cat "${D}/exit-nothing.txt" 2>/dev/null)"
if [ -z "${nothing}" ] || [ "${nothing}" = "exit=0" ]; then
  ng "無いパス \$D/nothing の登録が断られない（${nothing:-exit 不明}）"
fi

# 5. 置き場
if [ -z "$(find "${D}/home" -type f 2>/dev/null | head -n 1)" ]; then
  ng "GEKIDAN_HOME（\$D/home）の下にファイルが無い"
fi
if [ -n "$(find "${D}/fakehome" -mindepth 1 2>/dev/null | head -n 1)" ]; then
  ng "HOME（\$D/fakehome）の下に何かができている: $(cd "${D}/fakehome" && find . -mindepth 1 | head -n 3 | tr '\n' ' ')"
fi

exit "${fail}"
