#!/usr/bin/env bash
# daihon-check: worker-confine-project/s5-c3
# def-hash: sha256:1cfbd579f2cc303af0d2288f9cbc817fd26ae287ec78ad16ab8dc4121ec52a10
# 前からあるテスト: 518ca2b からの Kantoku/crates の差分で、テストのコードの行が消えた・書き換わっていない、
# テストの名前が全部残っている、#[ignore] を足していない
# （オーナーが kantoku-prompt-not-arg の Q-e で認めた、偽のエージェントが頼みを読む 8 行の書き換えは数えない）
set -u

BASE=518ca2b
K=Kantoku

if ! git -C "${K}" rev-parse --git-dir >/dev/null 2>&1; then
  echo "skip: ${K} が git のリポジトリでない" >&2
  exit 77
fi
if ! git -C "${K}" cat-file -e "${BASE}^{commit}" 2>/dev/null; then
  echo "skip: ${K} に ${BASE} の commit が無い" >&2
  exit 77
fi

d="$(mktemp -d)" || { echo "NG: 一時フォルダを作れない"; exit 1; }
trap 'rm -rf "${d}"' EXIT
export LC_ALL=C

# Rust のファイルを 1 つ読み、テストの範囲を出す。
#   T <行>    : #[cfg(test)] の mod / #[test] の関数の範囲の行（付いている属性の行を含む）
#   N <名前>  : #[test] の付いた関数の名前
#   M <名前>  : #[cfg(test)] の付いた外のファイルの mod（`mod x;`）
# 範囲の終わりは、項目の行と同じ字下げの `}` だけの行（rustfmt の形）。
cat > "${d}/scan.awk" <<'AWK'
function lead(s) { match(s, /^[ \t]*/); return substr(s, 1, RLENGTH) }
function strip(s) { sub(/^[ \t]+/, "", s); sub(/[ \t\r]+$/, "", s); return s }
function cnt(s, c,   n, i) { n = 0; for (i = 1; i <= length(s); i++) if (substr(s, i, 1) == c) n++; return n }
BEGIN { pend = ""; pstart = 0; inr = 0 }
{
  raw = $0; t = strip(raw)
  if (inr) {
    print "T " NR
    if (t == "}" && lead(raw) == rind) inr = 0
  }
  if (t ~ /^#\[cfg\(test\)\]/) { pend = "cfg"; pstart = NR; next }
  if (t ~ /^#\[test\]/) { pend = "test"; pstart = NR; next }
  if (pend != "" && (t == "" || t ~ /^#\[/ || t ~ /^\/\//)) next
  if (pend == "cfg" && t ~ /^(pub(\([^)]*\))?[ \t]+)?mod[ \t]+[A-Za-z0-9_]+/) {
    nm = t; sub(/^(pub(\([^)]*\))?[ \t]+)?mod[ \t]+/, "", nm); match(nm, /^[A-Za-z0-9_]+/); nm = substr(nm, 1, RLENGTH)
    if (!inr) for (i = pstart; i <= NR; i++) print "T " i
    if (t ~ /;$/) { print "M " nm }
    else if (!inr && !(t ~ /}$/ && cnt(t, "{") == cnt(t, "}"))) { inr = 1; rind = lead(raw) }
    pend = ""; next
  }
  if (pend == "test" && t ~ /^(pub(\([^)]*\))?[ \t]+)?((async|unsafe|const)[ \t]+)*fn[ \t]+[A-Za-z0-9_]+/) {
    nm = t; sub(/^(pub(\([^)]*\))?[ \t]+)?((async|unsafe|const)[ \t]+)*fn[ \t]+/, "", nm); match(nm, /^[A-Za-z0-9_]+/); nm = substr(nm, 1, RLENGTH)
    print "N " nm
    if (!inr) {
      for (i = pstart; i <= NR; i++) print "T " i
      if (!(t ~ /}$/ && cnt(t, "{") == cnt(t, "}"))) { inr = 1; rind = lead(raw) }
    }
    pend = ""; next
  }
  pend = ""
}
AWK

# --- 518ca2b のファイル ---
git -C "${K}" ls-tree -r --name-only "${BASE}" -- crates | grep '\.rs$' > "${d}/old-files" || true
if [ ! -s "${d}/old-files" ]; then
  echo "NG: ${BASE} の ${K}/crates に .rs のファイルが無い"
  exit 1
fi
: > "${d}/old-names"; : > "${d}/old-lines"; : > "${d}/old-testmods"
while IFS= read -r f; do
  if ! git -C "${K}" show "${BASE}:${f}" > "${d}/cur.rs" 2>/dev/null; then
    echo "NG: ${BASE}:${f} を読めない"
    exit 1
  fi
  awk -f "${d}/scan.awk" "${d}/cur.rs" > "${d}/scan.out"
  awk -v f="${f}" '$1 == "N" { print f ":" $2 }' "${d}/scan.out" >> "${d}/old-names"
  awk -v f="${f}" '$1 == "T" { print f ":" $2 }' "${d}/scan.out" >> "${d}/old-lines"
  # #[cfg(test)] の外のファイルの mod は、そのファイル（と下のフォルダ）を丸ごとテストのコードにする
  awk '$1 == "M" { print $2 }' "${d}/scan.out" | while IFS= read -r m; do
    dir="$(dirname "${f}")"; base="$(basename "${f}" .rs)"
    case "${base}" in
      lib|main|mod) md="${dir}" ;;
      *) md="${dir}/${base}" ;;
    esac
    printf '%s\n' "${md}/${m}.rs" "${md}/${m}/" >> "${d}/old-testmods"
  done
done < "${d}/old-files"

if [ ! -s "${d}/old-names" ]; then
  echo "NG: ${BASE} の ${K}/crates に #[test] の関数が見つからない"
  exit 1
fi

# --- 今のファイル（作業中のフォルダ。追跡していない新しいファイルも含む） ---
git -C "${K}" ls-files -co --exclude-standard -- crates | grep '\.rs$' | sort -u > "${d}/new-files" || true
: > "${d}/new-names"
while IFS= read -r f; do
  [ -f "${K}/${f}" ] || continue
  awk -f "${d}/scan.awk" "${K}/${f}" | awk -v f="${f}" '$1 == "N" { print f ":" $2 }' >> "${d}/new-names"
done < "${d}/new-files"

sort -u "${d}/old-names" > "${d}/old-names.s"
sort -u "${d}/new-names" > "${d}/new-names.s"
comm -23 "${d}/old-names.s" "${d}/new-names.s" > "${d}/missing"

# --- 差分 ---
if ! git -C "${K}" diff --no-renames --no-color --no-ext-diff --unified=0 "${BASE}" -- crates > "${d}/diff"; then
  echo "NG: git diff ${BASE} -- crates が失敗した"
  exit 1
fi
# D <古いパス> <古い行> : 消えた行（書き換えは消えた行と足した行の組で出る）
# I <新しいパス> <新しい行> : #[ignore] を足した行
awk '
  /^diff --git / { hdr = 1; next }
  hdr && /^--- / { op = substr($0, 5); sub(/^a\//, "", op); next }
  hdr && /^\+\+\+ / { np = substr($0, 5); sub(/^b\//, "", np); next }
  /^@@ / {
    hdr = 0
    o = $2; sub(/^-/, "", o); split(o, oa, ","); ol = oa[1] + 0
    n = $3; sub(/^\+/, "", n); split(n, na, ","); nl = na[1] + 0
    next
  }
  hdr { next }
  /^-/ { c = substr($0, 2); sub(/^[ \t]+/, "", c); sub(/[ \t\r]+$/, "", c); print "D\t" op "\t" ol "\t" c; ol++; next }
  /^\+/ { if ($0 ~ /#\[ignore/) print "I\t" np "\t" nl "\t"; nl++; next }
' "${d}/diff" > "${d}/changes"

# 数えない 8 行（ファイルと、前後の空白を除いた中身。どれもそのファイルで 1 回だけ）
cat > "${d}/exempt" <<'EOF'
crates/kantoku-core/tests/common/e2e.rs	for a in "$@"; do last="$a"; done
crates/kantoku-core/tests/common/e2e.rs	prompt="${{last#--print=}}"
crates/kantoku-core/tests/parallel_parts.rs	for a in "$@"; do last="$a"; done
crates/kantoku-core/tests/parallel_parts.rs	prompt="${{last#--print=}}"
crates/kantoku-core/tests/clarify_and_notify.rs	for a in "$@"; do last="$a"; done
crates/kantoku-core/tests/clarify_and_notify.rs	prompt="${{last#--print=}}"
crates/kantoku-core/tests/phase1_capabilities.rs	let worker_script = r##"for a in "$@"; do last="$a"; done
crates/kantoku-core/tests/phase1_capabilities.rs	prompt="${last#--print=}"
EOF

: > "${d}/bad-removed"
: > "${d}/exempted"
sort -u "${d}/old-lines" > "${d}/old-lines.s"
while IFS="$(printf '\t')" read -r kind p ln content; do
  [ "${kind}" = "D" ] || continue
  case "${p}" in *.rs) ;; *) continue ;; esac
  hit=""
  case "/${p}" in */tests/*) hit=1 ;; esac
  if [ -z "${hit}" ] && [ -s "${d}/old-testmods" ]; then
    while IFS= read -r tm; do
      case "${tm}" in
        */) case "${p}" in "${tm}"*) hit=1 ;; esac ;;
        *) [ "${p}" = "${tm}" ] && hit=1 ;;
      esac
    done < "${d}/old-testmods"
  fi
  if [ -z "${hit}" ] && grep -qxF "${p}:${ln}" "${d}/old-lines.s"; then
    hit=1
  fi
  [ -n "${hit}" ] || continue
  key="${p}$(printf '\t')${content}"
  if grep -qxF "${key}" "${d}/exempt"; then
    # 1 回だけ数えない: 当たった行を一覧から 1 つ外す
    awk -v k="${key}" 'done != 1 && $0 == k { done = 1; next } { print }' "${d}/exempt" > "${d}/exempt.n"
    mv "${d}/exempt.n" "${d}/exempt"
    echo "${p}:${ln}" >> "${d}/exempted"
    continue
  fi
  echo "${p}:${ln}" >> "${d}/bad-removed"
done < "${d}/changes"

awk -F '\t' '$1 == "I" { print $2 ":" $3 }' "${d}/changes" > "${d}/ignores" || true

ok=1
if [ -s "${d}/missing" ]; then
  echo "NG: ${BASE} にあったテストが今は無い: $(head -5 "${d}/missing" | tr '\n' ' ')（$(wc -l < "${d}/missing" | tr -d ' ') 個）"
  ok=0
fi
if [ -s "${d}/bad-removed" ]; then
  echo "NG: テストのコードの行が消えた・書き換わった（${BASE} の行）: $(head -5 "${d}/bad-removed" | tr '\n' ' ')（$(wc -l < "${d}/bad-removed" | tr -d ' ') 行）"
  ok=0
fi
if [ -s "${d}/ignores" ]; then
  echo "NG: 差分に #[ignore] を足した行がある: $(head -5 "${d}/ignores" | tr '\n' ' ')"
  ok=0
fi
[ "${ok}" = 1 ] || exit 1

echo "ok: ${BASE} のテスト $(wc -l < "${d}/old-names.s" | tr -d ' ') 個が全部残り、テストのコードの行の削除・書き換え（認められた $(wc -l < "${d}/exempted" | tr -d ' ') 行を除く）と #[ignore] の追加は無い"
exit 0
