#!/usr/bin/env bash
# daihon-check: browser-view/s1-c20
# def-hash: sha256:cc33870eef5eb88ca8f06461430f27c1e46b57c97cc8bf0fd8aa1a12a2e28021
# 見本の台本で形式チェック → s2-c2 の見出しを消して → s2-c1 に steps/ok を足して、の 3 回を確かめる
set -u

if [ -d "${HOME}/Gekidan/.tools/bin" ]; then
  PATH="${HOME}/Gekidan/.tools/bin:${PATH}"
fi
if ! command -v daihon >/dev/null 2>&1; then
  echo "daihon が見つからない" >&2
  exit 77
fi

ROOT="$(pwd)"
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "NG: Daihon/examples/v2 が無い"
  exit 1
fi
mkdir -p "${ROOT}/.tmp"
d="$(mktemp -d "${ROOT}/.tmp/try-view-notitle.XXXXXX")" || { echo "NG: 一時フォルダを作れない"; exit 1; }
trap 'rm -rf "${d}"' EXIT
cp -R "${ROOT}/Daihon/examples/v2/." "${d}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${d}" || exit 1

summary_counts() {
  # 「エラー N 件、警告 M 件」から "N M" を出す
  grep -E 'エラー [0-9]+ 件、警告 [0-9]+ 件' "$1" | tail -n 1 | sed -E 's/.*エラー ([0-9]+) 件、警告 ([0-9]+) 件.*/\1 \2/'
}

fail=0

# 1 回目
daihon validate > out1.txt 2>&1
c1=$?
s1="$(summary_counts out1.txt)"
if [ "${s1}" != "0 2" ]; then
  echo "NG: 1 回目の形式チェックがエラー 0 件・警告 2 件でない（${s1:-件数の行なし}、終了コード ${c1}）"
  cat out1.txt
  fail=1
fi

# 2 回目: s2-c2 の見出しの行を消す
perl -0pi -e 's/(s2-c2: [^\n]*\n(?:  - [^\n]*\n)*?)  - title: [^\n]*\n/$1/' daihon/scenarios/done-notify.md || { echo "NG: s2-c2 の見出しを消せない"; exit 1; }
daihon validate > out2.txt 2>&1
c2=$?
s2="$(summary_counts out2.txt)"
if [ "${s2}" != "0 3" ]; then
  echo "NG: 2 回目の形式チェックがエラー 0 件・警告 3 件でない（${s2:-件数の行なし}、終了コード ${c2}）"
  cat out2.txt
  fail=1
fi
added="$(grep '警告' out2.txt | grep 'done-notify' | grep 's2-c2' | grep '見出し')"
if [ -z "${added}" ]; then
  echo "NG: 2 回目に done-notify の s2-c2 に見出しが無いことを指す警告が出ない"
  fail=1
elif grep '警告' out1.txt | grep 'done-notify' | grep 's2-c2' | grep -q '見出し'; then
  echo "NG: s2-c2 の見出しの警告が 1 回目から出ていて、増えた 1 件になっていない"
  fail=1
fi

# 3 回目: 自動の確認 s2-c1 に steps と ok を足す
perl -0pi -e 's/(\[auto\] s2-c1: [^\n]*\n)/${1}  - steps: 失敗するコマンドを見張る\n  - ok: 失敗の記録が 1 行増える\n/' daihon/scenarios/done-notify.md || { echo "NG: s2-c1 に steps・ok を足せない"; exit 1; }
daihon validate > out3.txt 2>&1
c3=$?
if [ "${c3}" -ne 1 ]; then
  echo "NG: 3 回目の形式チェックの終了コードが 1 でない（${c3}）"
  cat out3.txt
  fail=1
fi
errs="$(grep 'エラー \[' out3.txt)"
if [ -z "${errs}" ]; then
  echo "NG: 3 回目にエラーの行が出ない"
  cat out3.txt
  fail=1
else
  bad="$(printf '%s\n' "${errs}" | grep -v -E 'done-notify.*s2-c1.*(steps|ok)' || true)"
  if [ -n "${bad}" ]; then
    echo "NG: 3 回目に done-notify の自動の確認 s2-c1 の steps・ok 以外を指すエラーがある: $(printf '%s' "${bad}" | head -n 1)"
    fail=1
  fi
  if ! printf '%s\n' "${errs}" | grep -q 'steps' || ! printf '%s\n' "${errs}" | grep -q 'ok'; then
    echo "NG: 3 回目のエラーが s2-c1 の steps と ok の両方を指していない"
    fail=1
  fi
fi

exit "${fail}"
