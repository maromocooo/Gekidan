#!/usr/bin/env bash
# daihon-check: daemon-parallel/s5-c1
# def-hash: sha256:e4be099b0d4782e83ad98ff645086af26e1c683b314a33a7b51218168dd8bdc7
# README（英語と日本語）の `kantoku auto-fix` の節に、並列で回す話が書いてあるかを確かめる。
# 英語の README のコードブロックの外にひらがな・カタカナが無いことも確かめる。
set -u

EN="Kantoku/README.md"
JA="Kantoku/README.ja.md"
for f in "${EN}" "${JA}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0
ng() { echo "NG: $*"; fail=1; }

# コードブロックの中の行を空にした写し（行番号はそのまま）
strip_code() {
  LC_ALL=C awk '
    /^[ \t]*(```|~~~)/ { infence = !infence; print ""; next }
    { if (infence) print ""; else print }
  ' "$1"
}

# `## ` か `### ` の見出しごとに節を切り出す（コードブロックの中の見出しは数えない）
split_sections() {
  # $1 = 元のファイル, $2 = 出力の接頭辞
  LC_ALL=C awk -v pre="$2" '
    /^[ \t]*(```|~~~)/ { infence = !infence }
    {
      if (!infence && ($0 ~ /^## / || $0 ~ /^### /)) { n++; out = pre "." n }
      if (n > 0) print >> out
    }
  ' "$1"
}

# 1 行の中に、与えたすべての正規表現（ERE）に当たる行があるか
line_has() {
  local file="$1"; shift
  local flags="$1"; shift
  local tmp="${d}/lh.$$"
  cp "${file}" "${tmp}"
  local re
  for re in "$@"; do
    LC_ALL=C grep -E ${flags} -- "${re}" "${tmp}" > "${tmp}.n" || { rm -f "${tmp}" "${tmp}.n"; return 1; }
    mv "${tmp}.n" "${tmp}"
  done
  rm -f "${tmp}"
  return 0
}

# 節の中の語
check_words() {
  local file="$1" miss=""
  LC_ALL=C grep -qF 'kantoku auto-fix' "${file}" || miss="${miss} kantoku-auto-fix"
  LC_ALL=C grep -qF 'parallel' "${file}" || miss="${miss} parallel"
  LC_ALL=C grep -qF 'worktree' "${file}" || miss="${miss} worktree"
  LC_ALL=C grep -qE '(^|[^A-Za-z0-9_])runs([^A-Za-z0-9_]|$)' "${file}" || miss="${miss} runs"
  LC_ALL=C grep -qF 'auto-fix-running.json' "${file}" || miss="${miss} auto-fix-running.json"
  LC_ALL=C grep -qE '(^|[^A-Za-z0-9_])after([^A-Za-z0-9_]|$)' "${file}" || miss="${miss} after"
  LC_ALL=C grep -qF '[confine]' "${file}" || miss="${miss} [confine]"
  printf '%s' "${miss}"
}

check_ja() {
  local f="$1" miss=""
  # 既定は 1 本ずつ
  line_has "${f}" "" 'parallel' '(既定|無ければ|無いとき|書かなければ)' '1' \
    || miss="${miss}|既定は1本ずつ"
  # 行ごとの作業場所で回し、登録したフォルダには触らない
  { LC_ALL=C grep -qE '(作業場所|worktree)' "${f}" \
    && line_has "${f}" "" '登録した(作業中の)?フォルダ' '(触ら|触れ|触りませ|変えず|変えな|変えませ|手を付け)'; } \
    || miss="${miss}|行ごとの作業場所で回し登録したフォルダに触らない"
  # after でつながった行は同時に回さない
  line_has "${f}" "" 'after' '同時' \
    || miss="${miss}|afterでつながった行は同時に回さない"
  # dev に入れるのは 1 本ずつ
  line_has "${f}" "" 'dev' '(1 ?本ずつ|1 ?つずつ|ひとつずつ|一本ずつ|一つずつ|順に|順番に)' '入れ' \
    || miss="${miss}|devに入れるのは1本ずつ"
  # 使用量の上限で止まるときは、ほかの回も止まり、数えない
  line_has "${f}" "" '(agent_limit|使用量の上限|デーモン全体)' '(ほか|他の)' '止' '数え(ず|な|ませ)' \
    || miss="${miss}|使用量の上限ではほかの回も止まり数えない"
  # dev でないリポジトリとサブモジュールのあるリポジトリでは今までどおり
  line_has "${f}" "" 'dev`? ?でない' 'サブモジュール' '今までどおり' '(1 ?本ずつ|登録したフォルダ|作業場所|worktree|同時)' \
    || miss="${miss}|devでない・サブモジュールのあるリポジトリでは今までどおり"
  printf '%s' "${miss}"
}

check_en() {
  local f="$1" miss=""
  line_has "${f}" "-i" 'parallel' '(default|without)' '(1|one)' \
    || miss="${miss}|default is one at a time"
  { LC_ALL=C grep -qiE 'worktree' "${f}" \
    && line_has "${f}" "-i" '(register|working tree|folder|director)' '(never touch|not touch|untouched|does not change|never changes|left alone|leaves? [^.]* alone|stays? as)'; } \
    || miss="${miss}|per-scenario worktree, registered folder untouched"
  line_has "${f}" "-i" 'after' '(same time|at once|concurrent|in parallel|simultaneous|together|side by side)' \
    || miss="${miss}|scenarios linked by after not run at the same time"
  line_has "${f}" "-i" 'dev' '(one at a time|one by one|one after another|in turn|serially|sequentially)' '(merge|into)' \
    || miss="${miss}|merging into dev one at a time"
  line_has "${f}" "-i" '(agent_limit|usage limit|whole daemon)' '(other|every|all)' 'stop' '(not count|n.t counted|without counting|no failed run|not .*counted)' \
    || miss="${miss}|usage limit stops other runs too, not counted"
  line_has "${f}" "-i" 'not (on )?`?dev' 'submodule' '(as before|unchanged|as until now|same as before|still)' '(one|register|worktree|at a time|parallel|working tree)' \
    || miss="${miss}|not-dev and submodule repositories as before"
  printf '%s' "${miss}"
}

# 言語ごとに、`kantoku auto-fix` を含む節のうち 1 つが全部を満たせばよい
check_lang() {
  # $1 = ファイル, $2 = ja|en
  local src="$1" lang="$2" pre="${d}/sec-$2"
  split_sections "${src}" "${pre}"
  local best="" bestmiss="" found=0 s words sem all
  for s in "${pre}".*; do
    [ -f "${s}" ] || continue
    LC_ALL=C grep -qF 'kantoku auto-fix' "${s}" || continue
    found=1
    words="$(check_words "${s}")"
    if [ "${lang}" = ja ]; then sem="$(check_ja "${s}")"; else sem="$(check_en "${s}")"; fi
    all="${words}${sem}"
    if [ -z "${all}" ]; then
      return 0
    fi
    # 見出しに `kantoku auto-fix` がある節を、理由を出す代表にする
    if [ -z "${best}" ] || head -n 1 "${s}" | LC_ALL=C grep -qF 'kantoku auto-fix'; then
      if [ -z "${best}" ] || ! head -n 1 "${best}" | LC_ALL=C grep -qF 'kantoku auto-fix'; then
        best="${s}"; bestmiss="words:${words} / 中身:${sem}"
      fi
    fi
  done
  if [ "${found}" = 0 ]; then
    ng "${src} に \`kantoku auto-fix\` を含む節（## か ### の見出しの範囲）が無い"
    return 1
  fi
  ng "${src} の節「$(head -n 1 "${best}")」に足りない: ${bestmiss}"
  return 1
}

check_lang "${JA}" ja
check_lang "${EN}" en

# 英語の README のコードブロックの外の行に、ひらがな・カタカナが無い
strip_code "${EN}" > "${d}/en-nocode.md"
hits=""
use_grep=0
for loc in "${LC_ALL:-}" C.UTF-8 en_US.UTF-8 UTF-8; do
  [ -n "${loc}" ] || continue
  if printf 'x\xe3\x81\x82\n' | LC_ALL="${loc}" grep -qP '[\x{3040}-\x{30FF}]' 2>/dev/null; then
    hits="$(LC_ALL="${loc}" grep -nP '[\x{3040}-\x{30FF}]' "${d}/en-nocode.md")"
    use_grep=1
    break
  fi
done
if [ "${use_grep}" = 0 ]; then
  if command -v perl >/dev/null 2>&1; then
    hits="$(perl -CSD -ne 'print "$.:$_" if /[\x{3040}-\x{30FF}]/' "${d}/en-nocode.md")"
  else
    echo "grep -P も perl も使えないので確かめられない" >&2
    exit 77
  fi
fi
if [ -n "${hits}" ]; then
  first="$(printf '%s\n' "${hits}" | head -n 1 | cut -c1-120)"
  ng "${EN} のコードブロックの外にひらがな・カタカナの行がある（$(printf '%s\n' "${hits}" | wc -l | tr -d ' ') 行。最初: ${first}）"
fi

if [ "${fail}" != 0 ]; then
  exit 1
fi
echo "OK: 両方の README の kantoku auto-fix の節に並列の説明があり、英語の README のコードブロックの外にかなが無い"
exit 0
