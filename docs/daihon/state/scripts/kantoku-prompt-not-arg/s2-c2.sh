#!/usr/bin/env bash
# daihon-check: kantoku-prompt-not-arg/s2-c2
# def-hash: sha256:602527dc7ccbd150a047fbe76b808eab78dd8d9d1707b8ff8f8724403d422adf
# da96ed0 の runner.rs と cli.rs のテストが、今も名前ごと残り、テストのコードの行が消えも書き換わりもしていないこと、
# #[ignore] が before_rusqlite_upgrade.rs の 1 行だけであることを確かめる。
set -u

base="da96ed0"
files="crates/kantoku-core/src/workers/runner.rs crates/kantoku-core/src/llm/cli.rs"

if ! command -v git >/dev/null 2>&1; then
  echo "git が無いので確かめられない" >&2
  exit 77
fi
if ! git -C Kantoku cat-file -e "${base}^{commit}" 2>/dev/null; then
  echo "Kantoku に ${base} の commit が無いので確かめられない" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# Rust のファイルを読み、#[test] の関数の名前（"N 名前"）と、テストのコードの行の番号（"L 番号"）を出す。
# テストのコードの行 = #[cfg(test)] の付いた mod の中の行と、#[test] の付いた関数の中の行。
cat > "${d}/scan.awk" <<'AWK'
function strip(s) {
  gsub(/\\\\/, "", s)
  gsub(/\\"/, "", s)
  gsub(/"[^"]*"/, "\"\"", s)
  gsub(/'\\''/, "", s)
  gsub(/'[^'\\]'/, "", s)
  gsub(/'\\.'/, "", s)
  sub(/\/\/.*/, "", s)
  return s
}
BEGIN { depth = 0; pcfg = 0; ptest = 0; nreg = 0 }
{
  line = $0
  starts = 0
  if (line ~ /^[ \t]*#\[cfg\(test\)\][ \t]*$/) { pcfg = 1 }
  else if (line ~ /^[ \t]*#\[test\][ \t]*$/) { ptest = 1 }
  else if (pcfg && line ~ /^[ \t]*(pub(\([^)]*\))?[ \t]+)?mod[ \t]/) { pcfg = 0; starts = 1 }
  else if (ptest && line ~ /^[ \t]*(pub(\([^)]*\))?[ \t]+)?(async[ \t]+)?fn[ \t]/) {
    ptest = 0; starts = 1
    nm = line
    sub(/^.*fn[ \t]+/, "", nm)
    sub(/[^A-Za-z0-9_].*$/, "", nm)
    print "N " nm
  }
  else if (line !~ /^[ \t]*(#|\/\/)/ && line !~ /^[ \t]*$/) { pcfg = 0; ptest = 0 }

  if (starts) { nreg++; rbase[nreg] = depth; ropen[nreg] = 0 }
  if (nreg > 0) print "L " NR

  s = strip(line)
  n = length(s)
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    if (c == "{") {
      depth++
      if (nreg > 0) ropen[nreg] = 1
    } else if (c == "}") {
      depth--
      while (nreg > 0 && ropen[nreg] && depth <= rbase[nreg]) nreg--
    }
  }
}
AWK

ng=0
: > "${d}/old-names"
: > "${d}/new-names"
for f in ${files}; do
  key="$(basename "${f}" .rs)"
  if ! git -C Kantoku show "${base}:${f}" > "${d}/old-${key}.rs" 2>/dev/null; then
    echo "NG: ${base} に ${f} が無い"
    exit 1
  fi
  if [ ! -f "Kantoku/${f}" ]; then
    echo "NG: 今の Kantoku/${f} が無い"
    exit 1
  fi
  awk -f "${d}/scan.awk" "${d}/old-${key}.rs" > "${d}/old-${key}.scan"
  awk -f "${d}/scan.awk" "Kantoku/${f}" > "${d}/new-${key}.scan"
  awk '$1 == "N" { print $2 }' "${d}/old-${key}.scan" >> "${d}/old-names"
  awk '$1 == "N" { print $2 }' "${d}/new-${key}.scan" >> "${d}/new-names"

  if ! grep -q '^N ' "${d}/old-${key}.scan"; then
    echo "NG: ${base} の ${f} から #[test] の関数の名前を取り出せない"
    exit 1
  fi

  # 消えた行（書き換わった行も、もとの行が消えた行として出る）の、da96ed0 のファイルでの行番号
  if ! git -C Kantoku diff -U0 "${base}" -- "${f}" > "${d}/diff-${key}" 2>/dev/null; then
    echo "NG: git diff ${base} -- ${f} が失敗した"
    exit 1
  fi
  awk '
    /^@@ / {
      h = $2; sub(/^-/, "", h)
      split(h, p, ",")
      a = p[1] + 0
      b = (index(h, ",") ? p[2] + 0 : 1)
      for (k = 0; k < b; k++) print a + k
    }' "${d}/diff-${key}" > "${d}/removed-${key}"

  awk '$1 == "L" { print $2 }' "${d}/old-${key}.scan" > "${d}/test-lines-${key}"
  hit="$(awk 'NR == FNR { t[$1] = 1; next } ($1 in t) { print $1 }' "${d}/test-lines-${key}" "${d}/removed-${key}")"
  if [ -n "${hit}" ]; then
    first="$(printf '%s\n' "${hit}" | head -n 1)"
    cnt="$(printf '%s\n' "${hit}" | wc -l | tr -d ' ')"
    text="$(sed -n "${first}p" "${d}/old-${key}.rs" | sed 's/^[ \t]*//')"
    echo "NG: ${f} のテストのコードの行が消えたか書き換わった（${cnt} 行。${base} の ${first} 行目: ${text}）"
    ng=1
  fi
done

# da96ed0 にあったテストの名前が、今の 2 つのファイルに全部あるか
missing="$(awk 'NR == FNR { h[$1] = 1; next } !($1 in h) { print $1 }' "${d}/new-names" "${d}/old-names" | tr '\n' ' ')"
if [ -n "${missing}" ]; then
  echo "NG: ${base} にあったテストが今のファイルに無い: ${missing}"
  ng=1
fi

# cli_commands_match_spec の頼みの位置を見る assert がそのまま残っているか
awk '
  /^[ \t]*fn cli_commands_match_spec\(/ { on = 1 }
  on { print }
  on && /^    }[ \t]*$/ { exit }
' "Kantoku/crates/kantoku-core/src/workers/runner.rs" > "${d}/spec-body"
if [ ! -s "${d}/spec-body" ]; then
  echo "NG: 今の runner.rs に cli_commands_match_spec が無い"
  ng=1
else
  for want in '"do it",' 'assert_eq!(c.args.last().unwrap(), "do it");' '"--print=do it",'; do
    if ! grep -qF -- "${want}" "${d}/spec-body"; then
      echo "NG: cli_commands_match_spec に頼みの位置を見る ${want} が無い"
      ng=1
    fi
  done
fi

# #[ignore] は before_rusqlite_upgrade.rs の 1 行だけか
grep -rn '#\[ignore' Kantoku/crates > "${d}/ignore" 2>/dev/null
n_ignore="$(wc -l < "${d}/ignore" | tr -d ' ')"
if [ "${n_ignore}" != "1" ] || ! grep -q 'before_rusqlite_upgrade\.rs:' "${d}/ignore"; then
  other="$(grep -v 'before_rusqlite_upgrade\.rs:' "${d}/ignore" | head -n 1)"
  echo "NG: #[ignore] の行が before_rusqlite_upgrade.rs の 1 行だけでない（${n_ignore} 行。${other}）"
  ng=1
fi

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
echo "ok: ${base} のテストの名前は全部あり、テストのコードの行は消えも書き換わりもせず、#[ignore] は before_rusqlite_upgrade.rs の 1 行だけ"
exit 0
