#!/usr/bin/env bash
# daihon-check: fix-stop-on-script/s1-c2
# def-hash: sha256:1b900435ec2433dc29af430ff218cc436ec39d6e73c1c50bf8ccc2f17301f7b5
# Kantoku の README に、開発役の報告の原因の欄・「台本」で止まること・Sakka の仕分けで戻ること・
# オーナーの判断待ち・--scenario で名指しすれば回せることが書かれているかを確かめる。
set -u

readme="Kantoku/README.md"
if [ ! -f "${readme}" ]; then
  echo "README が見つからない: ${readme}"
  exit 1
fi

# 確かめた段落（README の 1 行＝1 段落）を探す。引数はどれも同じ行に含まれるべき正規表現（大文字小文字を区別しない）。
# 見張り役の強いモデルの KANTOKU_VERIFY_CAUSE の行は、開発役の原因の欄と取り違えないよう除く。
has_line() {
  awk -v pats="$*" '
    BEGIN { n = split(pats, p, " ") }
    {
      line = tolower($0)
      gsub(/kantoku_verify_cause[^ ]*/, "", line)
      ok = 1
      for (i = 1; i <= n; i++) { if (line !~ p[i]) { ok = 0; break } }
      if (ok) { found = 1; exit }
    }
    END { exit(found ? 0 : 1) }
  ' "${readme}"
}

fail=0
check() {
  label="$1"; shift
  if has_line "$@"; then
    echo "ok: ${label}"
  else
    echo "見つからない: ${label}"
    fail=1
  fi
}

# 1. 開発役の報告の原因の欄の書き方と 3 つの値（製品・台本・分からない）
check "開発役の報告の原因の欄と 3 つの値" \
  '(開発役|developer|worker)' '(原因|cause)' '(製品|product)' '(台本|script)' '(分からない|unknown)'
# 2. 原因が「台本」なら残りの試行を回さずに止まり、詰まりとして Sakka に渡る
check "「台本」なら残りの試行を回さずに止まり、詰まりとして Sakka に渡る" \
  '(原因|cause)' '(台本|script)' '(残り|remaining|rest|further|without)' '(止|stop)' '(詰まり|stuck)' 'sakka'
# 3. triage.md で [declined] でも [applied] でも修正ループの順番待ちに戻る
check "triage.md の [declined] でも [applied] でも順番待ちに戻る" \
  'triage\.md' '\[declined\]' '\[applied\]' '(順番待ち|queue)'
# 4. [declined] で戻ったあとにまた「台本」と報告されるとオーナーの判断待ち
check "[declined] のあとにまた「台本」でオーナーの判断待ち" \
  '\[declined\]' '(台本|script)' '(オーナー|owner)'
# 5. 仕分け待ちやオーナーの判断待ちのシナリオも --scenario で名指しすれば回せる
check "仕分け待ち・オーナーの判断待ちも --scenario で回せる" \
  '--scenario' '(仕分け|triage)' '(オーナー|owner)'

exit "${fail}"
