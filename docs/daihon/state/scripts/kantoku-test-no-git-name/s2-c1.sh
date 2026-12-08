#!/usr/bin/env bash
# daihon-check: kantoku-test-no-git-name/s2-c1
# def-hash: sha256:60dcd3d72933a05f9e50dc60a6e02bc2c844ea3f27a31ce577bd60a59398aaff
#
# Kantoku/crates のテストのコード（tests/ の下と、ソースの #[cfg(test)] より後ろ）で
# "commit" を git に渡している箇所を全部拾い、それぞれが使う人の git の設定に頼らずに
# 名義を得ているか（-c user.name/user.email・名義の環境変数 4 つ・GIT_CONFIG_GLOBAL・
# そのリポジトリだけの git config user.name/user.email）を確かめる。
set -u

crates="Kantoku/crates"
if [ ! -d "${crates}" ]; then
  echo "NG: ${crates} が見つからない"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cat > "${d}/check.awk" <<'AWK'
function indent(s) { match(s, /^[ \t]*/); return RLENGTH }
function has(s, t) { return index(s, t) > 0 }
function provides(s) {
  if (has(s, "user.name=") && has(s, "user.email=")) return "-c"
  if (has(s, "GIT_AUTHOR_NAME") && has(s, "GIT_AUTHOR_EMAIL") && has(s, "GIT_COMMITTER_NAME") && has(s, "GIT_COMMITTER_EMAIL")) return "env"
  if (has(s, "GIT_CONFIG_GLOBAL")) return "GIT_CONFIG_GLOBAL"
  return ""
}
{ L[NR] = $0 }
END {
  n = NR
  start = 0
  if (intests == 1) start = 1
  else for (i = 1; i <= n; i++) if (L[i] ~ /^#\[cfg\(test\)\]/) { start = i; break }
  if (start == 0) exit 0
  cname = 0; cmail = 0
  for (i = start; i <= n; i++) {
    if (L[i] ~ /"config", *"user\.name"/) cname = 1
    if (L[i] ~ /"config", *"user\.email"/) cmail = 1
  }
  localcfg = (cname && cmail)
  for (i = start; i <= n; i++) {
    s = L[i]
    if (!has(s, "\"commit\"")) continue
    # git に渡していない "commit"（値の比べ、JSON のキー、定数など）は対象外
    if (has(s, "contains(\"commit\")") || has(s, "[\"commit\"]") || s ~ /"commit" *:/ || s ~ /&str *= *"commit"/) continue
    where = file ":" i
    if (provides(s) == "-c") { print "OK " where " その場で -c"; continue }
    p = index(s, "&[")
    q = index(s, "\"commit\"")
    if (p == 0 || p > q) {
      # 何行かに分けて書いた git の引数（"commit", だけの行）は読み取れないので落とす。
      # それ以外（assert の比べる値など）は git に渡していないので対象外。
      if (s ~ /^[ \t]*"commit",?[ \t]*$/) print "NG " where " 呼び方を読み取れない"
      continue
    }
    t = s; sub(/^[ \t]+/, "", t)
    if (!match(t, /^[A-Za-z_][A-Za-z0-9_]*\(/)) { print "NG " where " 補助の関数を読み取れない"; continue }
    name = substr(t, 1, RLENGTH - 1)
    def = 0
    for (j = i - 1; j >= start; j--) if (has(L[j], "fn " name "(") || has(L[j], "let " name " = |")) { def = j; break }
    if (def == 0) for (j = i + 1; j <= n; j++) if (has(L[j], "fn " name "(") || has(L[j], "let " name " = |")) { def = j; break }
    if (def == 0) {
      if (localcfg) { print "OK " where " " name " はこのファイルにないが、リポジトリだけの git config で名義を設定"; continue }
      print "NG " where " 補助の関数 " name " が見つからない"; continue
    }
    ind = indent(L[def]); body = L[def]
    for (k = def + 1; k <= n; k++) {
      body = body "\n" L[k]
      if (indent(L[k]) == ind && substr(L[k], ind + 1, 1) == "}") break
    }
    if ((has(body, "CARGO_BIN_EXE") || has(body, "cargo_bin")) && !has(body, "\"git\"")) continue
    m = provides(body)
    if (m != "") { print "OK " where " " name " が " m " で名義を渡す"; continue }
    if (localcfg) { print "OK " where " " name " のリポジトリに git config で名義を設定"; continue }
    print "NG " where " " name " が名義を渡していない（使う人の git の設定に頼る）"
  }
}
AWK

: > "${d}/out"
grep -rl --include='*.rs' '"commit"' "${crates}" | sort > "${d}/files"
while IFS= read -r f; do
  case "${f}" in
    */tests/*) intests=1 ;;
    *) intests=0 ;;
  esac
  awk -v intests="${intests}" -v file="${f}" -f "${d}/check.awk" "${f}" >> "${d}/out"
done < "${d}/files"

cat "${d}/out"
total="$(grep -c '' "${d}/out")"
bad="$(grep -c '^NG ' "${d}/out")"
echo "commit の箇所: ${total} / 漏れ: ${bad}"

rc=0
if [ "${total}" -eq 0 ]; then
  echo "NG: テストの中で git に commit させている箇所が 1 つも見つからない（探し方が合っていない）"
  rc=1
fi
if [ "${bad}" -ne 0 ]; then
  first="$(grep '^NG ' "${d}/out" | head -n 1 | sed 's/^NG //')"
  echo "NG: 名義を渡さずに commit している箇所が ${bad} 個ある（例: ${first}）"
  rc=1
fi

# watch_cli.rs の補助の関数 git そのもの
wc_file="${crates}/kantoku-cli/tests/watch_cli.rs"
if [ ! -f "${wc_file}" ]; then
  echo "NG: ${wc_file} が無い"
  rc=1
else
  body="$(awk '
    /^fn git\(/ { on = 1 }
    on { print }
    on && /^}/ { exit }
  ' "${wc_file}")"
  if [ -z "${body}" ]; then
    echo "NG: watch_cli.rs に補助の関数 git が見つからない"
    rc=1
  else
    ok=0
    case "${body}" in *user.name=*) case "${body}" in *user.email=*) ok=1 ;; esac ;; esac
    envs=0
    for v in GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL; do
      case "${body}" in *"${v}"*) envs=$((envs + 1)) ;; esac
    done
    if [ "${envs}" -eq 4 ]; then ok=1; fi
    case "${body}" in *GIT_CONFIG_GLOBAL*) ok=1 ;; esac
    if [ "${ok}" -ne 1 ]; then
      echo "NG: watch_cli.rs の補助の関数 git が名義を渡していない"
      rc=1
    else
      echo "watch_cli.rs の補助の関数 git は名義を渡している"
    fi
  fi
fi

exit "${rc}"
