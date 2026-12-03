#!/usr/bin/env bash
# daihon-check: browser-view/s1-c20
# def-hash: sha256:e331da8a27f7fb2473cb897703a0af9a7664957c112ecebf807865bb2d0b0a2f
# 見本の台本で 3 回 daihon validate を打ち、警告・エラーの数と中身を確かめる
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

command -v daihon >/dev/null 2>&1 || { echo "SKIP: daihon が無い"; exit 77; }
command -v perl >/dev/null 2>&1 || { echo "SKIP: perl が無い"; exit 77; }
src="Daihon/examples/v2"
[ -d "${src}" ] || { echo "SKIP: ${src} が無い"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
cp -R "${src}" "${d}/w"
cd "${d}/w" || exit 1
f="daihon/scenarios/done-notify.md"

fail() { echo "FAIL: $*"; exit 1; }

# 要約の行から件数を取り出す（エラー N 件、警告 M 件）
count_of() { # $1=出力ファイル $2=エラー|警告
  grep -E '形式チェック' "$1" | tail -n 1 | sed -nE "s/.*$2 ([0-9]+) 件.*/\\1/p"
}

# 1 回目: 見本のまま
daihon validate > "${d}/o1.txt" 2>&1
rc1=$?
e1="$(count_of "${d}/o1.txt" エラー)"; w1="$(count_of "${d}/o1.txt" 警告)"
echo "1 回目: rc=${rc1} エラー=${e1} 警告=${w1}"
[ "${e1}" = "0" ] || { cat "${d}/o1.txt"; fail "1 回目のエラーが 0 件でない（${e1}）"; }
[ "${w1}" = "2" ] || { cat "${d}/o1.txt"; fail "1 回目の警告が 2 件でない（${w1}）"; }

# 2 回目: 人の確認 s2-c2 の見出しの行を消す
perl -0pi -e 's/(s2-c2: [^\n]*\n(?:  - [^\n]*\n)*?)  - title: [^\n]*\n/$1/' "${f}" || fail "perl（見出しを消す）が失敗"
daihon validate > "${d}/o2.txt" 2>&1
rc2=$?
e2="$(count_of "${d}/o2.txt" エラー)"; w2="$(count_of "${d}/o2.txt" 警告)"
echo "2 回目: rc=${rc2} エラー=${e2} 警告=${w2}"
[ "${e2}" = "0" ] || { cat "${d}/o2.txt"; fail "2 回目のエラーが 0 件でない（${e2}）"; }
[ "${w2}" = "3" ] || { cat "${d}/o2.txt"; fail "2 回目の警告が 3 件でない（${w2}）"; }
grep -F '警告' "${d}/o1.txt" | grep -v '形式チェック' | sort > "${d}/w1.txt"
grep -F '警告' "${d}/o2.txt" | grep -v '形式チェック' | sort > "${d}/w2.txt"
comm -13 "${d}/w1.txt" "${d}/w2.txt" > "${d}/wnew.txt"
echo "増えた警告:"; cat "${d}/wnew.txt"
[ "$(grep -c . "${d}/wnew.txt")" = "1" ] || fail "増えた警告が 1 件として見分けられない"
grep -q 'done-notify' "${d}/wnew.txt" || fail "増えた警告が done-notify を指していない"
grep -q 's2-c2' "${d}/wnew.txt" || fail "増えた警告が s2-c2 を指していない"
grep -Eq '見出し|title' "${d}/wnew.txt" || fail "増えた警告が見出しの無いことを言っていない"

# 3 回目: 自動の確認 s2-c1 に steps と ok を足す
perl -0pi -e 's/(\[auto\] s2-c1: [^\n]*\n)/${1}  - steps: 失敗するコマンドを見張る\n  - ok: 失敗の記録が 1 行増える\n/' "${f}" || fail "perl（steps・ok を足す）が失敗"
daihon validate > "${d}/o3.txt" 2>&1
rc3=$?
echo "3 回目: rc=${rc3}"
cat "${d}/o3.txt"
[ "${rc3}" = "1" ] || fail "3 回目の終了コードが 1 でない（${rc3}）"
grep -E 'エラー \[' "${d}/o3.txt" > "${d}/err3.txt"
[ -s "${d}/err3.txt" ] || fail "3 回目にエラーの行が無い"

# s2-c1 の補助行の行番号の範囲（s2-c1 の行から、次のチェックの行の手前まで）
start="$(grep -n '\[auto\] s2-c1:' "${f}" | head -n 1 | cut -d: -f1)"
[ -n "${start}" ] || fail "書き換えた台本に s2-c1 の行が無い"
end="$(awk -v s="${start}" 'NR>s && /^- \[/ {print NR-1; exit}' "${f}")"
[ -n "${end}" ] || end="$(wc -l < "${f}" | tr -d ' ')"

while IFS= read -r line; do
  printf '%s\n' "${line}" | grep -q 'done-notify' || fail "done-notify を指さないエラーがある: ${line}"
  printf '%s\n' "${line}" | grep -Eq 'steps|ok' || fail "steps・ok のことでないエラーがある: ${line}"
  if ! printf '%s\n' "${line}" | grep -q 's2-c1'; then
    n="$(printf '%s\n' "${line}" | sed -nE 's/.*done-notify\.md:([0-9]+):.*/\1/p')"
    [ -n "${n}" ] && [ "${n}" -ge "${start}" ] && [ "${n}" -le "${end}" ] \
      || fail "自動の確認 s2-c1 を指さないエラーがある: ${line}"
  fi
done < "${d}/err3.txt"
grep -q 'steps' "${d}/err3.txt" || fail "steps を書いたことを指すエラーが無い"
grep -Eq '(^|[^a-z])ok([^a-z]|$)' "${d}/err3.txt" || fail "ok を書いたことを指すエラーが無い"

echo "OK: 1 回目 0/2、2 回目 0/3（s2-c2 の見出しなし）、3 回目 終了コード 1（s2-c1 の steps・ok）"
exit 0
