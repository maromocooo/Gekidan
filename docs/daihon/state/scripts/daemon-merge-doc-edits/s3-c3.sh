#!/usr/bin/env bash
# daihon-check: daemon-merge-doc-edits/s3-c3
# def-hash: sha256:c8a1b66e7ecf0d081e184718c2c0c27c0adfb57f07177adef8c36c968af50c0d
# 前からあるテストの関数の中に行を足した直しは判断待ちになり、新しいテストの関数を足すだけの直しは聞かずに dev に入る
set -u

ROOT="$(pwd)"
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので確かめられない"
  exit 77
fi
if [ ! -x "${ROOT}/.tools/bin/kantoku" ] || [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "kantoku か Daihon/examples/v2 が無いので確かめられない"
  exit 77
fi

TOP="$(mktemp -d)"
export KANTOKU_STRONG_MODEL=none
export PATH="${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"

cleanup() {
  for c in A B C; do
    if [ -d "${TOP}/${c}/s" ]; then
      KANTOKU_STATE_DIR="${TOP}/${c}/s" KANTOKU_DB_PATH="${TOP}/${c}/k.db" kantoku daemon stop >/dev/null 2>&1 || true
    fi
  done
  cd / || true
  rm -rf "${TOP}"
}
trap cleanup EXIT

fail=0
ng() { echo "NG: $*"; fail=1; }

# edit.sh の中身（回ごと）
write_edit() {
  c="$1"; f="$2"
  case "${c}" in
    A)
      # src/lib.rs の "        assert_eq!(super::one(), 1);" の行の前に "        return;" を足す（ほかの行は同じ）
      cat > "${f}" <<'EDIT'
printf '%s\n' 'pub fn one() -> i32 { 1 }' '' '#[cfg(test)]' 'mod tests {' '    #[test]' '    fn one() {' '        return;' '        assert_eq!(super::one(), 1);' '    }' '}' > src/lib.rs
EDIT
      ;;
    B)
      # tests/test_math.py の "    assert 1 == 1" の行の前に "    return" を足す
      cat > "${f}" <<'EDIT'
printf '%s\n' 'def test_one():' '    return' '    assert 1 == 1' > tests/test_math.py
EDIT
      ;;
    C)
      # 新しいテストの関数を足すだけ
      cat > "${f}" <<'EDIT'
printf '%s\n' 'def test_two():' '    assert 2 == 2' >> tests/test_math.py
printf '%s\n' 'pub fn one() -> i32 { 1 }' '' '#[cfg(test)]' 'mod tests {' '    #[test]' '    fn one() {' '        assert_eq!(super::one(), 1);' '    }' '    #[test]' '    fn two() {' '        assert_eq!(super::one() + 1, 2);' '    }' '}' > src/lib.rs
EDIT
      ;;
  esac
}

# 準備 D をして、流れ R をする。$1 = A・B・C、$2 = 待つ条件（decision か outcome）
run_case() {
  c="$1"; wait_for="$2"
  T="${TOP}/${c}"
  mkdir -p "${T}/s"
  export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db"

  # 準備 B（daemon-auto-merge の s1-c1）
  cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
  printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
  cd "${T}/w" || { echo "NG: (${c}) 作業フォルダに入れない"; return 1; }
  # 準備 H（fix-verdict-all-auto の s2-c1）: 写しの session-handoff から s1-c1 を除く
  H="${T}/h"; mkdir -p "${H}"
  awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${H}/sh.md" && cp "${H}/sh.md" daihon/scenarios/session-handoff.md && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json && rm -f daihon/state/scripts/session-handoff/s1-c1.sh || { echo "NG: (${c}) 準備 H ができない"; return 1; }
  rm -rf "${H}"

  # 準備 D: commit の前に写しへファイルを足す
  mkdir -p docs desk tests src
  printf '%s\n' '# notes' > notes.md
  printf '%s\n' 'use' > docs/usage.md
  printf '%s\n' '# agents' > desk/AGENTS.md
  printf '%s\n' 'test 1 = 1' > tests/test_cli.sh
  printf '%s\n' 'def test_one():' '    assert 1 == 1' > tests/test_math.py
  printf '%s\n' 'pub fn one() -> i32 { 1 }' '' '#[cfg(test)]' 'mod tests {' '    #[test]' '    fn one() {' '        assert_eq!(super::one(), 1);' '    }' '}' > src/lib.rs

  git init -q -b dev && git config user.name t && git config user.email t@example.invalid \
    && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
    || { echo "NG: (${c}) 準備の commit ができない"; return 1; }

  cat > "${T}/dev.sh" <<DEV
#!/bin/sh
echo call >> "${T}/calls"
touch fixed.txt
sh "${T}/edit.sh"
echo "KANTOKU_SUMMARY: 直した"
DEV
  write_edit "${c}" "${T}/edit.sh"
  printf '%s\n' '{"runs_per_day":5,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"

  # 流れ R
  kantoku auto-fix --enable --worker "cmd:sh ${T}/dev.sh" --max-retries 1 >"${T}/enable.out" 2>&1
  code=$?
  if [ "${code}" != "0" ]; then
    echo "NG: (${c}) kantoku auto-fix --enable が exit=${code} で終わった: $(tail -n 3 "${T}/enable.out" | tr '\n' ' ')"
    return 1
  fi
  if ! SAMPLE_CLI_FULL=1 kantoku daemon start >"${T}/start.out" 2>&1; then
    echo "NG: (${c}) kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
    return 1
  fi
  i=0
  while [ "${i}" -lt 60 ]; do
    if [ "${wait_for}" = "decision" ]; then
      n="$(kantoku daemon status --json 2>/dev/null | jq -r '(.auto_fix.repos[0].decisions // []) | length' 2>/dev/null)"
      [ "${n}" = "1" ] && break
    else
      o="$(kantoku daemon status --json 2>/dev/null | jq -r '.auto_fix.repos[0].last.outcome // empty' 2>/dev/null)"
      [ -n "${o}" ] && break
    fi
    sleep 1
    i=$((i + 1))
  done
  sleep 3
  kantoku daemon status --json > "${T}/st.json" 2>/dev/null
  kantoku daemon status > "${T}/st.txt" 2>/dev/null
  kantoku daemon stop >/dev/null 2>&1
  return 0
}

# (A)・(B) の結果を確かめる。$1 = 回、$2・$3 = 判断待ちの発見の文に要る文字列
check_decision() {
  c="$1"; w1="$2"; w2="$3"
  T="${TOP}/${c}"
  l_out="$(jq -r '.auto_fix.repos[0].last.outcome // empty' "${T}/st.json" 2>/dev/null)"
  [ "${l_out}" = "decision" ] || ng "(${c}) last.outcome が decision でない（${l_out:-なし}）"
  nl="$(git log --oneline dev 2>/dev/null | wc -l | tr -d ' ')"
  [ "${nl}" = "1" ] || ng "(${c}) git log --oneline dev が 1 行でない（${nl} 行）"
  F="$(jq -r '.auto_fix.repos[0].decisions[0].finding // empty' "${T}/st.json" 2>/dev/null)"
  if [ -z "${F}" ]; then
    ng "(${c}) decisions[0].finding が無い"
    return
  fi
  ff="daihon/state/findings/${F}.json"
  if [ ! -f "${ff}" ]; then
    ng "(${c}) ${ff} が無い"
    return
  fi
  txt="$(jq -r '(.summary // "") + " " + (.detail // "")' "${ff}" 2>/dev/null)"
  for w in "${w1}" "${w2}"; do
    printf '%s' "${txt}" | grep -qF -- "${w}" || ng "(${c}) 判断待ちの発見の summary と detail に ${w} が無い（$(printf '%s' "${txt}" | tr '\n' ' ' | cut -c1-200)）"
  done
}

# (C) の結果を確かめる
check_merged() {
  c="$1"
  T="${TOP}/${c}"
  l_out="$(jq -r '.auto_fix.repos[0].last.outcome // empty' "${T}/st.json" 2>/dev/null)"
  [ "${l_out}" = "merged" ] || ng "(${c}) last.outcome が merged でない（${l_out:-なし}）"
  git show dev:tests/test_math.py 2>/dev/null | grep -qF 'def test_two():' || ng "(${c}) git show dev:tests/test_math.py に def test_two(): が無い"
  git show dev:src/lib.rs 2>/dev/null | grep -qF 'fn two()' || ng "(${c}) git show dev:src/lib.rs に fn two() が無い"
}

if run_case A decision; then check_decision A 'src/lib.rs' 'one'; else fail=1; fi
if run_case B decision; then check_decision B 'tests/test_math.py' 'test_one'; else fail=1; fi
if run_case C outcome; then check_merged C; else fail=1; fi

exit "${fail}"
