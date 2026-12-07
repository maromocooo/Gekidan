#!/usr/bin/env bash
# daihon-check: fix-hints-new-and-inline/s2-c1
# def-hash: sha256:936f890a79959b49c3844e469b7f637b24aa5d0224b127774c03dbafd9963043
# 見本の台本 v2 を一時フォルダに写し、準備 H（session-handoff/s1-c1 を定義・記録・再実行用
# スクリプトから除く）をして、前からあるファイルとして src/lib.rs・src/more.rs・
# src/plain.rs・src/util.py を作って git に入れる。偽の開発役（lib.rs と util.py の assert の
# 期待値を変え、more.rs にテストの mod を足し、plain.rs の本体だけ変え、fixed.txt を作る）で
# session-handoff の修正ループをモデルなしで回し、終了コード 0・最後の空でない行が
# 「判定: merge してよい」で始まること、src/lib.rs と src/util.py の +1 -1 の行が 1 行ずつあること、
# src/more.rs と src/plain.rs がどの行にも無いこと、説明の行に「見当」があり「拾わない」が無いことを確かめる。

ROOT="$(pwd)"

KANTOKU=""
if command -v kantoku >/dev/null 2>&1; then
  KANTOKU="$(command -v kantoku)"
elif [ -x "${HOME}/Gekidan/.tools/bin/kantoku" ]; then
  KANTOKU="${HOME}/Gekidan/.tools/bin/kantoku"
elif [ -x "${ROOT}/Kantoku/target/release/kantoku" ]; then
  KANTOKU="${ROOT}/Kantoku/target/release/kantoku"
else
  echo "kantoku の実行ファイルが見つからない" >&2
  exit 77
fi
if [ ! -d "${ROOT}/Daihon/examples/v2" ] || [ ! -d "${ROOT}/Daihon/examples/sample-project" ]; then
  echo "見本（Daihon/examples/v2 か sample-project）が見つからない" >&2
  exit 77
fi
command -v git >/dev/null 2>&1 || { echo "git が無い" >&2; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が無い" >&2; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
W="${d}/w"

cp -R "${ROOT}/Daihon/examples/v2" "${W}" || { echo "NG: 見本の写しに失敗"; exit 1; }
mkdir -p "${W}/src"

cat >"${W}/src/lib.rs" <<'RS'
pub fn two() -> i32 { 2 }

#[cfg(test)]
mod tests {
    #[test]
    fn two_is_two() {
        assert_eq!(super::two(), 2);
    }
}
RS

printf '%s\n' 'pub fn three() -> i32 { 3 }' >"${W}/src/more.rs"

cat >"${W}/src/plain.rs" <<'RS'
pub fn one() -> i32 { 1 }

#[cfg(test)]
mod tests {
    #[test]
    fn one_is_one() {
        assert_eq!(super::one(), 1);
    }
}
RS

cat >"${W}/src/util.py" <<'PY'
def add(a, b):
    return a + b
assert add(1, 2) == 3
PY

# 準備 H（commit の前に、写しの session-handoff から s1-c1 を除く）
H="${d}/h"
mkdir -p "${H}"
(
  cd "${W}" &&
    awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md >"${H}/sh.md" &&
    cp "${H}/sh.md" daihon/scenarios/session-handoff.md &&
    jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json >"${H}/sh.json" &&
    cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json &&
    rm -f daihon/state/scripts/session-handoff/s1-c1.sh
) || { echo "NG: 準備 H に失敗"; exit 1; }

(
  cd "${W}" &&
    git init -q &&
    git add -A &&
    git -c user.name=t -c user.email=t@example.invalid commit -qm base
) || { echo "NG: git の準備に失敗"; exit 1; }

# 偽の開発役（修正ループの中では写しのフォルダで動く）
cat >"${d}/worker.sh" <<'SH'
set -e
sed 's/assert_eq!(super::two(), 2);/assert_eq!(super::two(), 3);/' src/lib.rs > src/lib.rs.new && mv src/lib.rs.new src/lib.rs
cat >> src/more.rs <<'X'

#[cfg(test)]
mod tests {
    #[test]
    fn three_is_three() {
        assert_eq!(super::three(), 3);
    }
}
X
sed 's/pub fn one() -> i32 { 1 }/pub fn one() -> i32 { 2 }/' src/plain.rs > src/plain.rs.new && mv src/plain.rs.new src/plain.rs
sed 's/assert add(1, 2) == 3/assert add(1, 2) == 4/' src/util.py > src/util.py.new && mv src/util.py.new src/util.py
touch fixed.txt
SH

out="${d}/out.txt"
code=0
(
  cd "${W}" &&
    SAMPLE_CLI_FULL=1 PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
      "${KANTOKU}" fix --scenario session-handoff --yes --no-model --max-retries 1 \
      --worker "cmd:sh ${d}/worker.sh"
) >"${out}" 2>"${d}/err.txt" || code=$?

fail=0
if [ "${code}" -ne 0 ]; then
  echo "NG: kantoku fix の終了コードが ${code}"
  fail=1
else
  echo "OK: kantoku fix の終了コードが 0"
fi

grep -v '^[[:space:]]*$' "${out}" >"${d}/nonempty.txt" || true
n="$(wc -l <"${d}/nonempty.txt" | tr -d ' ')"
if [ "${n}" -lt 1 ]; then
  echo "NG: 標準出力に空でない行が無い"
  fail=1
  : >"${d}/before.txt"
else
  last="$(sed -n "${n}p" "${d}/nonempty.txt")"
  case "${last}" in
    "判定: merge してよい"*) echo "OK: 最後の空でない行が「判定: merge してよい」で始まる" ;;
    *) echo "NG: 最後の空でない行が「判定: merge してよい」で始まらない: ${last}"; fail=1 ;;
  esac
  head -n "$((n - 1))" "${d}/nonempty.txt" >"${d}/before.txt"
fi

# それより前に、ファイルごとの行が 1 行ずつある
check_line() {
  c="$(grep -F -- "$1" "${d}/before.txt" | grep -F -- "$2" | grep -F -c -- "$3" || true)"
  if [ "${c}" -eq 1 ]; then
    echo "OK: $1 と $2 と $3 を含む行が 1 行ある"
  else
    echo "NG: $1 と $2 と $3 を含む行が ${c} 行"
    fail=1
  fi
}
check_line 'src/lib.rs' '+1' '-1'
check_line 'src/util.py' '+1' '-1'

# どの行にも src/more.rs と src/plain.rs が無い
for p in 'src/more.rs' 'src/plain.rs'; do
  if grep -q -F -- "${p}" "${out}"; then
    echo "NG: 標準出力に ${p} を含む行がある"
    grep -F -- "${p}" "${out}" >&2
    fail=1
  else
    echo "OK: 標準出力のどの行にも ${p} が無い"
  fi
done

# 一覧の説明の行（「文書とテスト」を含む行）
grep -F '文書とテスト' "${out}" >"${d}/desc.txt" || true
if [ ! -s "${d}/desc.txt" ]; then
  echo "NG: 「文書とテスト」を含む行が無い"
  fail=1
else
  if grep -q -F '見当' "${d}/desc.txt"; then
    echo "OK: 「文書とテスト」の行に「見当」がある"
  else
    echo "NG: 「文書とテスト」の行に「見当」が無い"
    cat "${d}/desc.txt" >&2
    fail=1
  fi
  if grep -q -F '拾わない' "${d}/desc.txt"; then
    echo "NG: 「文書とテスト」の行に「拾わない」がある"
    cat "${d}/desc.txt" >&2
    fail=1
  else
    echo "OK: 「文書とテスト」の行に「拾わない」が無い"
  fi
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- 標準出力 ---" >&2
  cat "${out}" >&2
fi
exit "${fail}"
