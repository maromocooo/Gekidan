#!/usr/bin/env bash
# daihon-check: worker-confine-project/s4-c1
# def-hash: sha256:9587d3963f338df8401f3b9ef2949b1348ed4beda079bfd3535fdf4227f449ae
# Kantoku の README（英語と日本語）に [confine] の説明がそろい、英語の README のコードブロックの外にかなが無いこと
set -u

en="Kantoku/README.md"
ja="Kantoku/README.ja.md"
fail=0
ng() { echo "NG: $*"; fail=1; }

for f in "${en}" "${ja}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 1. 両方に語がある
for f in "${en}" "${ja}"; do
  for w in '[confine]' 'mode' 'off' 'files' 'files+shell' 'read' 'domains' 'unconfined'; do
    if ! grep -qF -- "${w}" "${f}"; then
      ng "${f} に ${w} が無い"
    fi
  done
done

# [confine] の節を取り出す（見出しから次の見出しまで）
awk '/^#+ .*\[confine\]/{on=1; print; next} on && /^#+ /{on=0} on' "${en}" > "${d}/en.txt"
awk '/^#+ .*\[confine\]/{on=1; print; next} on && /^#+ /{on=0} on' "${ja}" > "${d}/ja.txt"
[ -s "${d}/en.txt" ] || ng "${en} に [confine] の節が無い"
[ -s "${d}/ja.txt" ] || ng "${ja} に [confine] の節が無い"

has() { # has <file> <label> <pattern(ERE)>
  if ! grep -qE -- "$3" "$1"; then
    ng "$2"
  fi
}

# 2. 既定は off
has "${d}/en.txt" "英語の README に mode の既定が off と書いてない" '"off" \(default\)|`mode` is `off` when'
has "${d}/ja.txt" "日本語の README に mode の既定が off と書いてない" '"off"（既定）|無ければ `off`'

# 3. 閉じたときに動かなくなること
grep -E 'What stops working' "${d}/en.txt" > "${d}/en-stop.txt" || true
has "${d}/en-stop.txt" "英語の README の動かなくなることにネットワークが無い" 'network'
has "${d}/en-stop.txt" "英語の README の動かなくなることに git の全体の設定が無い" 'global git configuration'
has "${d}/en-stop.txt" "英語の README の動かなくなることに一覧に無いホームの中の道具が無い" 'under the home folder that are not on the `read` list'
grep -E '動かなくなること' "${d}/ja.txt" > "${d}/ja-stop.txt" || true
has "${d}/ja-stop.txt" "日本語の README の動かなくなることにネットワークが無い" 'ネットワーク'
has "${d}/ja-stop.txt" "日本語の README の動かなくなることに git の全体の設定が無い" 'git の全体の設定'
has "${d}/ja-stop.txt" "日本語の README の動かなくなることに一覧に無いホームの中の道具が無い" '一覧に無いホームの中の道具'

# 4. 閉じても残る穴
grep -E 'Holes that remain' "${d}/en.txt" > "${d}/en-hole.txt" || true
has "${d}/en-hole.txt" "英語の README の残る穴にホームの外が無い" 'outside the home folder'
has "${d}/en-hole.txt" "英語の README の残る穴に一時の場所が無い" 'temporary'
has "${d}/en-hole.txt" "英語の README の残る穴にシェルから読めることが無い" 'read from the shell'
has "${d}/en-hole.txt" "英語の README の残る穴に macOS のユーザーごとの一時の場所に書けることが無い" 'macOS.*per-user temporary folder is writable'
grep -E '残る穴' "${d}/ja.txt" > "${d}/ja-hole.txt" || true
has "${d}/ja-hole.txt" "日本語の README の残る穴にホームの外が無い" 'ホームの外'
has "${d}/ja-hole.txt" "日本語の README の残る穴に一時の場所が無い" '一時の場所'
has "${d}/ja-hole.txt" "日本語の README の残る穴にシェルから読めることが無い" 'シェルから読め'
has "${d}/ja-hole.txt" "日本語の README の残る穴に macOS のユーザーごとの一時の場所に書けることが無い" 'macOS.*ユーザーごとの一時の場所に書け'

# 5. 確かめていないこと（Linux の bwrap・socat、codex・agy は閉じない）
grep -E 'Not checked' "${d}/en.txt" > "${d}/en-nc.txt" || true
for w in 'Linux' 'bwrap' 'socat' 'codex' 'agy' 'not confined'; do
  has "${d}/en-nc.txt" "英語の README の確かめていないことに ${w} が無い" "${w}"
done
grep -E '確かめていない' "${d}/ja.txt" > "${d}/ja-nc.txt" || true
for w in 'Linux' 'bwrap' 'socat' 'codex' 'agy' '閉じません'; do
  has "${d}/ja-nc.txt" "日本語の README の確かめていないことに ${w} が無い" "${w}"
done

# 6. 英語の README のコードブロックの外の行に grep -nP '[\x{3040}-\x{30FF}]'
awk '/^[[:space:]]*(```|~~~)/{inb=!inb; print ""; next} { if (inb) print ""; else print }' "${en}" > "${d}/en-prose.txt"
if printf 'x\n' | grep -qP 'x' 2>/dev/null; then
  grep -nP '[\x{3040}-\x{30FF}]' "${d}/en-prose.txt" > "${d}/kana.txt" || true
else
  # BSD grep には -P が無いので、同じ正規表現を perl で当てる
  perl -CSD -ne 'print "$.:$_" if /[\x{3040}-\x{30FF}]/' "${d}/en-prose.txt" > "${d}/kana.txt"
fi
if [ -s "${d}/kana.txt" ]; then
  first="$(head -n 1 "${d}/kana.txt")"
  ng "英語の README のコードブロックの外にかながある: ${first}"
fi

exit "${fail}"
