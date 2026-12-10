#!/usr/bin/env bash
# daihon-check: ci-catch-failure/s1-c1
# def-hash: sha256:4c5b6c250a7f1cc710157e6bf6b847ec932c2e1375d2ff73d9fa81f8c8528513
#
# 4 つのリポジトリの .github/workflows/ の .yml/.yaml を読み、run: の中で
# 引用符の外の単独の | で tee に流している行・cargo の出力を流している行を集め、
# 失敗を拾える形（shell: bash / pipefail を含む shell / defaults の shell /
# 前の行の set ... pipefail / すぐ次の空でない行の PIPESTATUS）かを調べる。
set -u

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

dirs=".github/workflows Daihon/.github/workflows Sakka/.github/workflows Kantoku/.github/workflows"

# サブモジュールが取られていない（空のフォルダ）ときは、この環境では確かめられない
for sub in Daihon Sakka Kantoku; do
  if [ ! -d "${sub}" ] || [ -z "$(ls -A "${sub}" 2>/dev/null)" ]; then
    echo "サブモジュール ${sub} が取られていないので確かめられない" >&2
    exit 77
  fi
done

fail=0
: > "${d}/files.txt"
for dir in ${dirs}; do
  if [ ! -d "${dir}" ]; then
    echo "NG: ${dir} が無い"
    fail=1
    continue
  fi
  find "${dir}" -type f \( -name '*.yml' -o -name '*.yaml' \) | LC_ALL=C sort >> "${d}/files.txt"
done

cat > "${d}/scan.awk" <<'AWK'
function ltrim(s) { sub(/^[ \t]+/, "", s); return s }
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
function indent_of(s,   n) { n = match(s, /[^ ]/); return n ? n - 1 : length(s) }
function unq(v) {
  v = trim(v)
  if (v ~ /^".*"$/ || v ~ /^'.*'$/) { v = substr(v, 2, length(v) - 2) }
  else { sub(/[ \t]+#.*$/, "", v) }
  return trim(v)
}
function shell_ok(sh) { sh = unq(sh); return (sh == "bash" || index(sh, "pipefail") > 0) }
function path_str(   i, p) { p = ""; for (i = 1; i <= sd; i++) p = p (i > 1 ? "/" : "") sk[i]; return p }
function dcount(   i, c) { c = 0; for (i = 1; i <= depth; i++) if (stk[i] == "D" || stk[i] == "S") c++; return c }
function first_word(s,   w, c, i) {
  s = ltrim(s); w = ""
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    if (c ~ /[ \t;|&)]/) break
    if (c != "\"" && c != "'") w = w c
  }
  sub(/^.*\//, "", w)
  return w
}
# 1 行を文字ごとに読み、引用符の状態（stk）を進める。流している所があれば 1 を返す。
function scan(line,   i, c, n, nx, pv, seg, flow, rest, m, w) {
  n = length(line); seg = ""; flow = 0
  for (i = 1; i <= n; i++) {
    c = substr(line, i, 1); nx = substr(line, i + 1, 1); pv = (i > 1) ? substr(line, i - 1, 1) : ""
    top = stk[depth]
    if (top == "S") { if (c == "'") depth--; continue }
    if (top == "D") {
      if (c == "\\") { i++; continue }
      if (c == "\"") { depth--; continue }
      if (c == "$" && nx == "(") { stk[++depth] = "P"; i++; continue }
      continue
    }
    # N か P（引用符の外。ただし D の中の $( ) は引用符の中として数える）
    inq = dcount() > 0
    if (c == "\\") { i++; if (!inq) seg = seg "x"; continue }
    if (c == "'") { stk[++depth] = "S"; if (!inq) seg = seg "Q"; continue }
    if (c == "\"") { stk[++depth] = "D"; if (!inq) seg = seg "Q"; continue }
    if (c == "$" && nx == "(") { stk[++depth] = "P"; i++; if (!inq) seg = seg " "; continue }
    if (c == "(") { stk[++depth] = "P"; if (!inq) seg = seg " "; continue }
    if (c == ")") { if (top == "P") depth--; if (!inq) seg = seg " "; continue }
    if (c == "#" && (i == 1 || pv ~ /[ \t]/)) break
    if (c == "<" && nx == "<" && substr(line, i + 2, 1) != "<" && heredoc_pending == "") {
      rest = substr(line, i)
      if (match(rest, /^<<-?[ \t]*['"]?[A-Za-z0-9_]+['"]?/)) {
        w = substr(rest, 1, RLENGTH); gsub(/^<<-?[ \t]*/, "", w); gsub(/['"]/, "", w)
        heredoc_pending = w
      }
    }
    if (inq) continue
    if (c == "|") {
      if (nx == "|") { i++; seg = ""; continue }
      if (pv == "|") { seg = ""; continue }
      if (nx == "&") i++
      rest = substr(line, i + 1)
      if (seg ~ /(^|[^A-Za-z0-9_.-])cargo([ \t]|$)/ || first_word(rest) == "tee") flow = 1
      seg = ""
      continue
    }
    if (c == ";" || c == "&") { seg = ""; continue }
    seg = seg c
  }
  return flow
}
function flush_run(   i, j, t, flow, pf, ok, why, sdep, k, savestk, saved) {
  if (rn == 0) return
  depth = 1; stk[1] = "N"; heredoc = ""; heredoc_pending = ""; pf = 0
  for (i = 1; i <= rn; i++) {
    t = trim(RL[i])
    if (heredoc != "") {
      if (t == heredoc) { heredoc = ""; continue }
      if (t == "" || substr(t, 1, 1) == "#") continue
      saved = depth; for (k = 1; k <= depth; k++) savestk[k] = stk[k]
      depth = 1; stk[1] = "N"; hp = heredoc_pending
      flow = scan(RL[i])
      depth = saved; for (k = 1; k <= depth; k++) stk[k] = savestk[k]; heredoc_pending = hp
    } else {
      if (t == "") continue
      if (depth == 1 && substr(t, 1, 1) == "#") continue
      sdep = depth
      flow = scan(RL[i])
      if (heredoc_pending != "") { heredoc = heredoc_pending; heredoc_pending = "" }
    }
    if (flow) {
      ok = 0; why = "-"
      if (rstep in step_shell) { if (shell_ok(step_shell[rstep])) { ok = 1; why = "step の shell: " unq(step_shell[rstep]) } }
      else if (job_shell[step_job[rstep]] != "" && shell_ok(job_shell[step_job[rstep]])) { ok = 1; why = "job の defaults の shell" }
      else if (wf_shell != "" && shell_ok(wf_shell)) { ok = 1; why = "workflow の defaults の shell" }
      if (!ok && pf) { ok = 1; why = "前の行の set ... pipefail" }
      if (!ok) {
        for (j = i + 1; j <= rn; j++) {
          if (trim(RL[j]) == "") continue
          if (index(RL[j], "PIPESTATUS") > 0) { ok = 1; why = "次の行の PIPESTATUS" }
          break
        }
      }
      nf_ = ++fn
      F_step[nf_] = rstep; F_line[nf_] = RN[i]; F_text[nf_] = t; F_ok[nf_] = ok; F_why[nf_] = why
    }
    if (sdep == 1 && heredoc == "" && t ~ /(^|[;&|( \t])set[ \t].*pipefail/) pf = 1
  }
  rn = 0
}
function end_block() { if (inblock) { flush_run(); inblock = 0 } }
BEGIN { sd = 0; ns = 0; cur = 0; inblock = 0; rn = 0; fn = 0; wf_shell = ""; steps_indent = -1 }
{
  line = $0; sub(/\r$/, "", line)
  if (inblock) {
    if (trim(line) == "" ) { if (bindent >= 0) { rn++; RL[rn] = ""; RN[rn] = FNR }; next }
    ind = indent_of(line)
    if (ind > bkey) {
      if (bindent < 0) bindent = ind
      rn++; RL[rn] = (ind >= bindent) ? substr(line, bindent + 1) : ltrim(line); RN[rn] = FNR
      next
    }
    end_block()
  }
  if (trim(line) == "" || substr(ltrim(line), 1, 1) == "#") next
  ind = indent_of(line)
  body = substr(line, ind + 1)
  isitem = 0
  if (body ~ /^-([ \t]|$)/) {
    isitem = 1; dash = ind
    while (sd > 0 && si[sd] >= dash) sd--
    if (sd > 0 && sk[sd] == "steps" && sd >= 3 && sk[1] == "jobs") {
      ns++; cur = ns; step_job[cur] = sk[2]; step_name[cur] = ""; steps_depth = sd
    }
    m = match(body, /^-[ \t]+/)
    if (!m) next
    ind = ind + RLENGTH; body = substr(body, RLENGTH + 1)
  }
  if (!match(body, /^("[^"]*"|'[^']*'|[A-Za-z0-9_.-]+)[ \t]*:([ \t]|$)/)) next
  key = substr(body, 1, RLENGTH); sub(/[ \t]*:[ \t]*$/, "", key); key = unq(key)
  val = substr(body, RLENGTH + 1)
  while (sd > 0 && si[sd] >= ind) sd--
  if (cur > 0 && !(steps_depth <= sd && sk[steps_depth] == "steps")) cur = 0
  sd++; sk[sd] = key; si[sd] = ind
  p = path_str()
  if (p == "defaults/run/shell") wf_shell = val
  if (sd == 5 && sk[1] == "jobs" && sk[3] == "defaults" && sk[4] == "run" && key == "shell") job_shell[sk[2]] = val
  stepkey = (cur > 0 && sd == steps_depth + 1)
  if (stepkey && key == "name") step_name[cur] = unq(val)
  if (stepkey && key == "uses" && step_name[cur] == "") step_name[cur] = unq(val)
  if (stepkey && key == "shell") step_shell[cur] = val
  if (stepkey && key == "run") {
    v = trim(val)
    if (v ~ /^[|>]/) { inblock = 1; bkey = ind; bindent = -1; rn = 0; rstep = cur }
    else if (v != "") { rn = 1; RL[1] = unq(v); RN[1] = FNR; rstep = cur; flush_run() }
  }
}
END {
  end_block()
  for (i = 1; i <= fn; i++) {
    s = F_step[i]; nm = step_name[s]; if (nm == "") nm = "(名前なし " s " 番目)"
    printf "%s\t%s\t%s\t%s\t%s\t%s\n", (F_ok[i] ? "OK" : "NG"), step_job[s] "/" nm, F_line[i], F_why[i], F_text[i], FILENAME
  }
}
AWK

: > "${d}/result.tsv"
while IFS= read -r f; do
  [ -n "${f}" ] || continue
  awk -f "${d}/scan.awk" "${f}" >> "${d}/result.tsv" || { echo "NG: ${f} を読めなかった"; fail=1; }
done < "${d}/files.txt"

ng=0
qs_tee=0
kt_test=0
while IFS="$(printf '\t')" read -r st step lno why text file; do
  [ -n "${st}" ] || continue
  if [ "${st}" = "NG" ]; then
    echo "NG: ${file} のステップ「${step}」の ${lno} 行目は、失敗を拾えない流し方: ${text}"
    ng=$((ng + 1))
  else
    echo "OK: ${file} のステップ「${step}」の ${lno} 行目（${why}）: ${text}"
    case "${file}" in
      .github/workflows/quick-start.yml)
        case "${text}" in *tee*) qs_tee=1 ;; esac ;;
      Kantoku/.github/workflows/*)
        case "${text}" in *"cargo test"*) kt_test=1 ;; esac ;;
    esac
  fi
done < "${d}/result.tsv"

if [ "${qs_tee}" -ne 1 ]; then
  echo "NG: 拾えると数えた行に、Gekidan の quick-start.yml の tee の行が無い"
  fail=1
fi
if [ "${kt_test}" -ne 1 ]; then
  echo "NG: 拾えると数えた行に、Kantoku の cargo test の行が無い"
  fail=1
fi
if [ "${ng}" -gt 0 ]; then
  fail=1
fi
echo "拾えない行: ${ng} 件"
[ "${fail}" -eq 0 ] || exit 1
exit 0
