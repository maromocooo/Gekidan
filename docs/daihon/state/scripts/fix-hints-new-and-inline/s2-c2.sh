#!/usr/bin/env bash
# daihon-check: fix-hints-new-and-inline/s2-c2
# def-hash: sha256:780b816cbeb5cdf494ddb47b9c7eeab6db45b6ba5b46256bc4fe7b012e516a8e
# s2-c1 と同じ準備（見本の台本 v2 の写しに準備 H をして session-handoff/s1-c1 を除き、
# src/lib.rs・src/more.rs・src/plain.rs・src/util.py を前からあるファイルとして git に入れ、
# 同じ偽の開発役を置く）を新しい一時フォルダに作り、session-handoff の修正ループを
# --json 付きでモデルなしで回す。終了コード 0 と、
# jq -c '[.changed_existing[] | {path, kind, added, removed}] | sort_by(.path)' の出力が
# 期待どおり（src/lib.rs と src/util.py の source_test、+1 -1）であることを確かめる。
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

out="${d}/out.json"
code=0
(
  cd "${W}" &&
    SAMPLE_CLI_FULL=1 PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
      "${KANTOKU}" fix --scenario session-handoff --yes --no-model --max-retries 1 \
      --worker "cmd:sh ${d}/worker.sh" --json
) >"${out}" 2>"${d}/err.txt" || code=$?

fail=0
if [ "${code}" -ne 0 ]; then
  echo "NG: kantoku fix の終了コードが ${code}"
  fail=1
else
  echo "OK: kantoku fix の終了コードが 0"
fi

want='[{"path":"src/lib.rs","kind":"source_test","added":1,"removed":1},{"path":"src/util.py","kind":"source_test","added":1,"removed":1}]'
jcode=0
got="$(jq -c '[.changed_existing[] | {path, kind, added, removed}] | sort_by(.path)' "${out}" 2>"${d}/jqerr.txt")" || jcode=$?
if [ "${jcode}" -ne 0 ]; then
  echo "NG: jq が終了コード ${jcode} で失敗した"
  cat "${d}/jqerr.txt" >&2
  fail=1
elif [ "${got}" = "${want}" ]; then
  echo "OK: jq の出力が期待どおり: ${got}"
else
  echo "NG: jq の出力が期待と違う: ${got}"
  echo "  期待: ${want}" >&2
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- 標準出力（JSON） ---" >&2
  cat "${out}" >&2
  echo "--- 標準エラー（末尾） ---" >&2
  tail -n 20 "${d}/err.txt" >&2
fi
exit "${fail}"
