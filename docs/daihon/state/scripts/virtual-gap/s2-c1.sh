#!/usr/bin/env bash
# daihon-check: virtual-gap/s2-c1
# def-hash: sha256:5d2cb8598822890ed3fa4393268b1e08a24f4a9cc653724d44c40bfce4506538
# s1-c1 で記録した仮想テストの穴が、sakka prompt の「今の台本の要約」に、仕分けの要るものとして出るかを確かめる。
set -u

# 前の手順（s1-c1）の人の記録（by: human）は、目印 DAIHON_AGENT のあるシェルからはできない決まり。
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT の付いたシェルでは前の手順（人の記録）ができないため、この環境では確かめられない"
  exit 77
fi

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

root="$(pwd)"
find_bin() {
  # $1: サブモジュールのフォルダ名, $2: 実行ファイル名
  if [ -x "${root}/$1/target/release/$2" ]; then
    echo "${root}/$1/target/release/$2"
  elif command -v "$2" >/dev/null 2>&1; then
    command -v "$2"
  fi
}
daihon_bin="$(find_bin Daihon daihon)"
sakka_bin="$(find_bin Sakka sakka)"
if [ -z "${daihon_bin}" ]; then
  echo "daihon が見つからない"
  exit 77
fi
if [ -z "${sakka_bin}" ]; then
  echo "sakka が見つからない"
  exit 77
fi

src="${root}/Daihon/examples/v2"
if [ ! -d "${src}" ]; then
  src="${HOME}/Gekidan/Daihon/examples/v2"
fi
if [ ! -d "${src}" ]; then
  echo "NG: 見本 Daihon/examples/v2 が見つからない"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-gap"
cp -R "${src}" "${w}" || { echo "NG: 見本を写せない"; exit 1; }

# 前の手順（s1-c1）: 実機の s1-c1 の失敗を、仮想の s1-c2 と対にして記録する
out="$(cd "${w}" && "${daihon_bin}" check done-notify s1-c1 --fail --reason '許可したのに通知が出ない' --gap s1-c2 2>&1)"
code=$?
echo "${out}"
if [ "${code}" -ne 0 ]; then
  echo "NG: 前の手順の daihon check が終了コード ${code} で終わった"
  exit 1
fi

# このチェックの操作: sakka prompt
prompt="$(cd "${w}" && "${sakka_bin}" prompt --root . 2>&1)"
pcode=$?
if [ "${pcode}" -ne 0 ]; then
  echo "sakka prompt の終了コード: ${pcode}"
fi

# 「## 今の台本の要約」の節（次の「==========」の区切りか、「# 」の大見出しの前まで）
summary="$(printf '%s\n' "${prompt}" | awk '
  /^## 今の台本の要約/ { p = 1; print; next }
  p && (/^==========/ || /^# /) { p = 0 }
  p { print }
')"
if [ -z "${summary}" ]; then
  echo "NG: sakka prompt の出力に「今の台本の要約」が出ない"
  exit 1
fi

# 要約の中の「### 仮想テストの穴（仕分けが要る）」の小節（次の「### 」の前まで）
gaps="$(printf '%s\n' "${summary}" | awk '
  /^### / { p = (index($0, "仮想テストの穴") > 0 && index($0, "仕分け") > 0); if (p) print; next }
  p { print }
')"
echo "--- 今の台本の要約の、仮想テストの穴の小節"
echo "${gaps}"
if [ -z "${gaps}" ]; then
  echo "NG: 「今の台本の要約」に、仕分けの要る仮想テストの穴の小節が出ない"
  exit 1
fi

line="$(printf '%s\n' "${gaps}" | grep -F -- '- `done-notify`' | grep -F -- '`s1-c2` が通った' | grep -F -- '実機の `s1-c1` が落ちた')"
if [ -z "${line}" ]; then
  echo "NG: 「今の台本の要約」の仕分けの要る仮想テストの穴に、done-notify の穴（s1-c2 が通って s1-c1 が実機で落ちた）が出ない"
  exit 1
fi

echo "OK: ${line}"
exit 0
